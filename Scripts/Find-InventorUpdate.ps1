#Requires -Version 7.0

<#
.SYNOPSIS
	Finds the Inventor updates and releases that Autodesk published after the files in Source/Content/.

.DESCRIPTION
	Reads the public Inventor release notes on help.autodesk.com. Each release has an index of its updates, with one
	page for each update (ex. updates/Inventor_ReleaseNotes_updates_2026_4_1_fixed_bugs_november_html.html is
	2026.4.1). The script compares the newest update of each tracked release with its folder in Source/Content/.

	The tracked releases are the releases that Autodesk supports: the newest release in Source/Content/ and the three
	before it. The script also looks for the next release, which has no folder yet.

	The release notes give no download link. To import an update, find its link (Docs/Autodesk-Installers.md) and run
	the Import workflow.

	The script downloads no Autodesk installer, and changes no file. With -CreateIssue, it opens one GitHub issue for
	each new update or release (with the GitHub CLI), and skips an issue that has the same title.

	If a release notes page that must exist cannot be read, or has update links that the script cannot read, the script
	stops. Autodesk can change the page names, and a wrong "up to date" result would hide the updates.

.PARAMETER ContentFolder
	The folder with one subfolder for each release. The default is Source/Content/.

.PARAMETER CreateIssue
	Opens a GitHub issue for each new update or release. Without it, the script only returns the results.

.EXAMPLE
	./Scripts/Find-InventorUpdate.ps1

.EXAMPLE
	./Scripts/Find-InventorUpdate.ps1 -CreateIssue
#>
[CmdletBinding()]
param(
	[string] $ContentFolder,

	[switch] $CreateIssue
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repositoryRoot = Split-Path -Parent $PSScriptRoot
if (-not $ContentFolder) {
	$ContentFolder = Join-Path $repositoryRoot 'Source' 'Content'
}

# Autodesk supports the current release and the three before it.
$supportedReleaseCount = 4
$releaseNotesRoot = 'https://help.autodesk.com/cloudhelp/{0}/ENU/Inventor-ReleaseNotes/files/'
$updateIndexName = 'Inventor_ReleaseNotes_updates_html.html'
$releaseNotesName = 'Inventor_ReleaseNotes_release_notes_html.html'
$repositoryUrl = 'https://github.com/tylerwarner33/autodesk-inventor-api'

# Returns the page text, or $null if the page does not exist.
function Get-ReleaseNotesPage([string] $PageUrl) {
	$response = Invoke-WebRequest -Uri $PageUrl -SkipHttpErrorCheck -MaximumRetryCount 3 -RetryIntervalSec 10
	if ($response.StatusCode -eq 404) {
		return $null
	}
	if ($response.StatusCode -ne 200) {
		throw "'$PageUrl' gives HTTP $($response.StatusCode)."
	}

	return [string] $response.Content
}

# The newest update in the update index of a release, or $null if the index does not exist or lists no update.
function Get-NewestUpdate([int] $ReleaseYear) {
	$indexUrl = ($releaseNotesRoot -f $ReleaseYear) + $updateIndexName
	$indexPage = Get-ReleaseNotesPage $indexUrl
	if ($null -eq $indexPage) {
		return $null
	}

	# Ex. updates/Inventor_ReleaseNotes_updates_2026_4_1_fixed_bugs_november_html.html is 2026.4.1, released in
	# November. 2026_0_1 is 2026.0.1, and 2026_4 is 2026.4.0. Each update link of the year must have this format, or a
	# new update could stay hidden. So the first pattern accepts each path and both types of quotes, and the second one
	# checks the format.
	$linkPattern = "^updates/Inventor_ReleaseNotes_updates_$($ReleaseYear)_(?<release>\d+(?:_\d+)?)_fixed_bugs_(?<month>[a-z]+)_html\.html$"
	$updates = foreach ($hrefMatch in [regex]::Matches($indexPage, "href\s*=\s*[`"'](?<link>[^`"']*_updates_$($ReleaseYear)_[^`"']*)[`"']")) {
		$link = $hrefMatch.Groups['link'].Value
		$linkMatch = [regex]::Match($link, $linkPattern)
		if (-not $linkMatch.Success) {
			throw "The update link '$link' has an unknown format. Autodesk can have changed the release notes. Read $indexUrl."
		}

		$releaseParts = @($linkMatch.Groups['release'].Value.Split('_') | ForEach-Object { [int] $_ })
		$updatePatch = $releaseParts.Count -gt 1 ? $releaseParts[1] : 0
		[pscustomobject]@{
			Version         = [version]::new($ReleaseYear, $releaseParts[0], $updatePatch)
			Month           = (Get-Culture).TextInfo.ToTitleCase($linkMatch.Groups['month'].Value)
			ReleaseNotesUrl = ($releaseNotesRoot -f $ReleaseYear) + $link
		}
	}

	return $updates | Sort-Object Version -Descending | Select-Object -First 1
}

function New-UpdateIssueBody([pscustomobject] $Result) {
	$currentVersion = $Result.PackagedVersion ? "- Current version: $($Result.PackagedVersion)`n" : ''
	$summary = $Result.PackagedVersion `
		? "Autodesk released the Inventor $($Result.NewVersion) update ($($Result.ReleaseMonth))." `
		: "Autodesk released Inventor $($Result.ReleaseYear). Source/Content/ has no folder for it yet."

	@"
$summary

$currentVersion- New version: $($Result.NewVersion)
- [Release notes]($($Result.ReleaseNotesUrl))

To add it:

1. Find the download links in [Autodesk Inventor installers]($repositoryUrl/blob/main/Docs/Autodesk-Installers.md).
2. Run the Import workflow with the inputs for this release in [Development]($repositoryUrl/blob/main/Docs/Development.md#run-the-import-workflow). For a new release, first add it to ``releases`` in ``Packages.json``.
3. Review and merge the pull request of the import, then publish with the Release workflow.

This issue comes from the Track Updates workflow.
"@
}

$packagedVersions = @(Get-ChildItem -LiteralPath $ContentFolder -Directory |
		Where-Object Name -Match '^\d{4}\.\d+\.\d+$' |
		ForEach-Object { [version] $_.Name } |
		Group-Object Major |
		ForEach-Object { $_.Group | Sort-Object -Descending | Select-Object -First 1 })
if ($packagedVersions.Count -eq 0) {
	throw "'$ContentFolder' holds no release folder."
}

$newestReleaseYear = ($packagedVersions | Measure-Object Major -Maximum).Maximum
$trackedVersions = @($packagedVersions | Where-Object Major -gt ($newestReleaseYear - $supportedReleaseCount) | Sort-Object Major)

$results = @(
	foreach ($packagedVersion in $trackedVersions) {
		$releaseYear = $packagedVersion.Major
		$newestUpdate = Get-NewestUpdate $releaseYear

		if ($null -eq $newestUpdate) {
			# A release without an update has no update index yet. After its first update, the index must exist.
			if ($packagedVersion -gt [version]::new($releaseYear, 0, 0)) {
				throw "The update index of Inventor $releaseYear has no update, but Source/Content/ holds $packagedVersion. Autodesk can have changed the release notes. Read $(($releaseNotesRoot -f $releaseYear) + $updateIndexName)."
			}
			Write-Host "Inventor $releaseYear has no update yet ($packagedVersion)."
			continue
		}

		if ($newestUpdate.Version -lt $packagedVersion) {
			throw "Source/Content/ holds $packagedVersion, which is newer than the newest update $($newestUpdate.Version) in the release notes. Autodesk can have changed the release notes."
		}
		if ($newestUpdate.Version -eq $packagedVersion) {
			Write-Host "Inventor $releaseYear is up to date ($packagedVersion)."
			continue
		}

		[pscustomobject]@{
			ReleaseYear     = $releaseYear
			PackagedVersion = $packagedVersion.ToString()
			NewVersion      = $newestUpdate.Version.ToString()
			ReleaseMonth    = $newestUpdate.Month
			ReleaseNotesUrl = $newestUpdate.ReleaseNotesUrl
			Title           = "Update the Inventor $releaseYear packages to $($newestUpdate.Version)"
		}
	}

	# The next release: its release notes appear on the day of the release.
	$nextReleaseYear = $newestReleaseYear + 1
	$nextReleaseNotesUrl = ($releaseNotesRoot -f $nextReleaseYear) + $releaseNotesName
	if ($null -eq (Get-ReleaseNotesPage $nextReleaseNotesUrl)) {
		Write-Host "Inventor $nextReleaseYear is not released yet."
	}
	else {
		$nextReleaseUpdate = Get-NewestUpdate $nextReleaseYear
		$nextVersion = $nextReleaseUpdate ? $nextReleaseUpdate.Version : [version]::new($nextReleaseYear, 0, 0)
		[pscustomobject]@{
			ReleaseYear     = $nextReleaseYear
			PackagedVersion = $null
			NewVersion      = $nextVersion.ToString()
			ReleaseMonth    = $nextReleaseUpdate ? $nextReleaseUpdate.Month : $null
			ReleaseNotesUrl = $nextReleaseUpdate ? $nextReleaseUpdate.ReleaseNotesUrl : $nextReleaseNotesUrl
			Title           = "Add the Inventor $nextReleaseYear packages"
		}
	}
)

if ($CreateIssue) {
	$existingTitles = @(gh issue list --state all --limit 1000 --json title --jq '.[].title')
	if ($LASTEXITCODE -ne 0) {
		throw 'The GitHub CLI could not read the issues.'
	}

	foreach ($result in $results) {
		if ($result.Title -in $existingTitles) {
			Write-Host "An issue exists: $($result.Title)"
			continue
		}

		gh issue create --title $result.Title --body (New-UpdateIssueBody $result)
		if ($LASTEXITCODE -ne 0) {
			throw "The issue '$($result.Title)' could not be created."
		}
	}
}

$results
