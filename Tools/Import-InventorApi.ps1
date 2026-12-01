#Requires -Version 7.0

<#
.SYNOPSIS
	Copies the Inventor API files into Source/Content/<version>/ from Autodesk installer files.

.DESCRIPTION
	Reads the release media of an Inventor release, and optionally an Inventor update. Installs nothing and runs
	no Autodesk program. Extracts only the files that Packages.json names. The files stay byte for byte as Autodesk
	supplies them.

	- The release media gives the release (RTM) files. For 2025 and later it is the .7z archive of the direct
	  download. For older releases it is a .zip file of the installer media.
	- An update .exe holds Windows Installer patches (.msp). Most API files in a patch are binary deltas (PA19).
	  The script applies them to the RTM files with ApplyPatchToFileW, in the sequence of the patches. A patch must
	  target the RTM version or the result of the patch before it.

	A source can be a file or an https URL on an autodesk.com host. Read Docs/Autodesk-Installers.md for the links.

	Each .dll must have a valid Autodesk signature. The package version is <product year>.<update>.<patch>. It
	comes from the file version of Autodesk.iLogic.Interfaces.dll.

	Source/Content/ keeps one folder for each release: the newest update. The import removes an older folder of the
	same release, and stops if a newer folder exists.

	Needs Windows (Windows Installer and mspatcha.dll) and 7-Zip (7z.exe in PATH or in Program Files).

.PARAMETER Media
	The release media: a .7z archive (2025 and later) or a .zip file (older releases). A path or a URL.

.PARAMETER Update
	An Inventor update .exe. A path or a URL. Needs a .7z release media.

.PARAMETER Version
	Replaces the version that the script reads from the files.

.PARAMETER WorkFolder
	The folder for downloads and temporary files. The default is the temporary folder. The script removes its
	files from it at the end.

.PARAMETER Force
	Replaces a Source/Content/<version>/ folder that exists.

.EXAMPLE
	./Tools/Import-InventorApi.ps1 -Media 'https://efulfillment.autodesk.com/…/Inventor_Professional_2026_English_Win_64bit_db_002_002.7z' -Update 'https://up1.autodesk.com/prd/2026/INVPROSA/…/Inventor_2026.1_Update.exe'

.EXAMPLE
	./Tools/Import-InventorApi.ps1 -Media "$env:USERPROFILE\Downloads\Inventor_2021.zip"
#>
[CmdletBinding()]
param(
	[Parameter(Mandatory)]
	[string] $Media,

	[string] $Update,

	[ValidatePattern('^\d{4}\.\d+\.\d+$')]
	[string] $Version,

	[string] $WorkFolder = [System.IO.Path]::GetTempPath(),

	[switch] $Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -Namespace InventorApi -Name MsPatch -MemberDefinition @'
[DllImport("mspatcha.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern bool ApplyPatchToFileW(string patchFileName, string oldFileName, string newFileName, uint applyOptionFlags);
'@

$repositoryRoot = Split-Path -Parent $PSScriptRoot
$manifest = Get-Content -LiteralPath (Join-Path $repositoryRoot 'Packages.json') -Raw | ConvertFrom-Json
$contentFolder = Join-Path $repositoryRoot 'Source' 'Content'

# The release media holds the installed tree of Inventor under this path.
$mediaRoot = 'x64\INV'
$installRoot = 'PF\ADSK\INV'

# The files to look for: each DLL, and the XML documentation beside it when there is one.
$wantedFiles = foreach ($package in $manifest.packages) {
	$folder = $package.folder.Replace('/', '\')
	[pscustomobject]@{ Folder = $folder; Name = "$($package.assembly).dll"; Required = $true }
	[pscustomobject]@{ Folder = $folder; Name = "$($package.assembly).xml"; Required = $package.xml }
}

function Get-SevenZip {
	$command = Get-Command 7z -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
	if ($command) {
		return $command.Source
	}

	$path = Join-Path $env:ProgramFiles '7-Zip' '7z.exe'
	if (Test-Path -LiteralPath $path) {
		return $path
	}

	throw '7-Zip is necessary. Install it, or put 7z.exe in PATH.'
}

function Invoke-SevenZip([string[]] $Arguments) {
	$output = & $script:sevenZip @Arguments 2>&1
	if ($LASTEXITCODE -ne 0) {
		throw "7-Zip failed ($LASTEXITCODE): $($output -join [Environment]::NewLine)"
	}

	return $output
}

function Get-ArchiveEntry([string] $Archive) {
	# The technical listing has one "Path = " line for each entry. The first one is the archive itself.
	Invoke-SevenZip @('l', '-slt', '-ba', $Archive) |
		Where-Object { $_ -like 'Path = *' } |
		ForEach-Object { $_.Substring(7) }
}

function Get-SourceFile([string] $Value, [string] $Folder) {
	if ($Value -notmatch '^[a-z]+://') {
		return (Resolve-Path -LiteralPath $Value).ProviderPath
	}

	$uri = [uri] $Value
	if ($uri.Scheme -ne 'https' -or -not ($uri.Host -eq 'autodesk.com' -or $uri.Host.EndsWith('.autodesk.com'))) {
		throw "'$Value' is not an https URL on an autodesk.com host."
	}

	$path = Join-Path $Folder ([System.IO.Path]::GetFileName($uri.AbsolutePath))
	Write-Host "Download $($uri.AbsoluteUri)"

	$client = [System.Net.Http.HttpClient]::new()
	$client.Timeout = [System.Threading.Timeout]::InfiniteTimeSpan
	try {
		$response = $client.GetAsync($uri, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead).GetAwaiter().GetResult()
		$null = $response.EnsureSuccessStatusCode()
		$stream = $response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
		$file = [System.IO.File]::Create($path)
		try {
			$stream.CopyTo($file)
		}
		finally {
			$file.Dispose()
			$stream.Dispose()
		}
	}
	finally {
		$client.Dispose()
	}

	return $path
}

function Assert-AutodeskSignature([string] $Path) {
	$signature = Get-AuthenticodeSignature -LiteralPath $Path
	$isAutodesk = $signature.Status -eq 'Valid' -and $signature.SignerCertificate.Subject -match 'O="Autodesk, Inc\."'

	if (-not $isAutodesk) {
		throw "'$(Split-Path -Leaf $Path)' does not have a valid Autodesk signature (status: $($signature.Status))."
	}
}

# Windows Installer through its COM API. The database opens read only.
function Get-MsiRows([string] $Path, [string] $Query) {
	$installer = New-Object -ComObject WindowsInstaller.Installer
	$database = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($Path, 0))
	$view = $database.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $database, @($Query))
	$null = $view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)

	try {
		while ($record = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)) {
			$count = $record.GetType().InvokeMember('FieldCount', 'GetProperty', $null, $record, $null)
			, @(foreach ($column in 1..$count) {
					$record.GetType().InvokeMember('StringData', 'GetProperty', $null, $record, @([int] $column))
				})
		}
	}
	finally {
		$null = $view.GetType().InvokeMember('Close', 'InvokeMethod', $null, $view, $null)
		$null = [System.Runtime.InteropServices.Marshal]::ReleaseComObject($view)
		$null = [System.Runtime.InteropServices.Marshal]::ReleaseComObject($database)
	}
}

function Get-PatchInfo([string] $Path) {
	$installer = New-Object -ComObject WindowsInstaller.Installer
	$xml = [xml] $installer.GetType().InvokeMember('ExtractPatchXMLData', 'InvokeMethod', $null, $installer, @($Path))
	$product = $xml.MsiPatch.TargetProduct

	[pscustomobject]@{
		Path           = $Path
		Name           = Split-Path -Leaf $Path
		ProductCode    = $product.TargetProductCode.'#text'
		TargetVersion  = [version] $product.TargetVersion.'#text'
		UpdatedVersion = $product['UpdatedVersion'] ? [version] $product.UpdatedVersion : $null
		Sequence       = [version] $xml.MsiPatch.SequenceData.Sequence
	}
}

# Windows Installer compares the target version by major, minor, and build (MajorMinorUpdate).
function Test-SameBuild([version] $A, [version] $B) {
	$A.Major -eq $B.Major -and $A.Minor -eq $B.Minor -and $A.Build -eq $B.Build
}

# The File key of each wanted file. A patch cabinet names its files by these keys. The same file name can occur in
# more than one folder, so the key comes from the folder of the File, Component, and Directory tables.
function Get-FileKeys([string] $Msi) {
	$directories = @{}
	foreach ($row in Get-MsiRows $Msi 'SELECT `Directory`,`Directory_Parent`,`DefaultDir` FROM `Directory`') {
		# DefaultDir is "[short|]long", or "target:source". The administrative image uses the source name.
		$name = ($row[2] -split ':')[-1]
		$directories[$row[0]] = @{ Parent = $row[1]; Name = ($name -split '\|')[-1] }
	}

	$components = @{}
	foreach ($row in Get-MsiRows $Msi 'SELECT `Component`,`Directory_` FROM `Component`') {
		$components[$row[0]] = $row[1]
	}

	$paths = @{}
	foreach ($row in Get-MsiRows $Msi 'SELECT `File`,`Component_`,`FileName` FROM `File`') {
		$name = ($row[2] -split '\|')[-1]
		if ($name -notin $wantedFiles.Name) {
			continue
		}

		$parts = @()
		$id = $components[$row[1]]
		while ($id -and $directories.ContainsKey($id)) {
			$entry = $directories[$id]
			if ($entry.Parent -and $entry.Name -ne '.') {
				$parts = , $entry.Name + $parts
			}
			$id = $entry.Parent
		}

		$path = (($parts + $name) -join '\')
		if ($paths.ContainsKey($path)) {
			throw "Inventor.msi has more than one file at '$path'."
		}

		$paths[$path] = $row[0]
	}

	$keys = @{}
	foreach ($file in $wantedFiles) {
		$path = "$installRoot\$($file.Folder)\$($file.Name)"
		if ($paths.ContainsKey($path)) {
			$keys[$path] = $paths[$path]
		}
	}

	return $keys
}

# Extracts the wanted files of the release media to <Folder>\x64\INV\PF\ADSK\INV\..., and Inventor.msi from a .7z.
function Expand-Media([string] $Path, [string] $Folder) {
	$extension = [System.IO.Path]::GetExtension($Path)

	if ($extension -eq '.7z') {
		$entries = @("$mediaRoot\Inventor.msi") + @($wantedFiles | ForEach-Object { "$mediaRoot\$installRoot\$($_.Folder)\$($_.Name)" })
		$null = Invoke-SevenZip (@('x', $Path, "-o$Folder", '-y') + $entries)
		return
	}

	if ($extension -ne '.zip') {
		throw "'$Path' is not a .7z or .zip release media."
	}

	$zip = [System.IO.Compression.ZipFile]::OpenRead($Path)
	try {
		foreach ($file in $wantedFiles) {
			# The full suffix excludes the older interop copies.
			$suffix = "/$mediaRoot/$installRoot/$($file.Folder)/$($file.Name)".Replace('\', '/')
			$found = @($zip.Entries | Where-Object {
					$_.FullName.Replace('\', '/').EndsWith($suffix, [StringComparison]::OrdinalIgnoreCase)
				})

			if ($found.Count -gt 1) {
				throw "'$Path' holds more than one '$($file.Name)'."
			}

			if ($found.Count -eq 1) {
				# The destination name comes from Packages.json, never from the zip entry.
				$target = Join-Path $Folder $mediaRoot $installRoot $file.Folder $file.Name
				$null = New-Item -ItemType Directory -Force (Split-Path $target)
				[System.IO.Compression.ZipFileExtensions]::ExtractToFile($found[0], $target)
			}
		}
	}
	finally {
		$zip.Dispose()
	}
}

# Applies the patches of an update .exe to the RTM files in <Tree>\x64\INV\PF\ADSK\INV\...
function Install-UpdatePatch([string] $UpdatePath, [string] $Tree, [string] $Folder) {
	Assert-AutodeskSignature $UpdatePath

	$msi = Join-Path $Tree $mediaRoot 'Inventor.msi'
	$property = @{}
	foreach ($row in Get-MsiRows $msi "SELECT ``Property``,``Value`` FROM ``Property`` WHERE ``Property``='ProductCode' OR ``Property``='ProductVersion'") {
		$property[$row[0]] = $row[1]
	}

	$patchNames = @(Get-ArchiveEntry $UpdatePath | Where-Object { $_ -match '^x64\\INV\\Inventor\.[\d.]+\.msp$' })
	if ($patchNames.Count -eq 0) {
		throw "'$(Split-Path -Leaf $UpdatePath)' holds no x64\INV\Inventor.<version>.msp."
	}

	$patchFolder = Join-Path $Folder 'patches'
	$null = Invoke-SevenZip (@('e', $UpdatePath, "-o$patchFolder", '-y') + $patchNames)

	$patches = foreach ($name in $patchNames) {
		$info = Get-PatchInfo (Join-Path $patchFolder (Split-Path -Leaf $name))
		if ($info.ProductCode -ne $property.ProductCode) {
			throw "$($info.Name) is for product $($info.ProductCode), not $($property.ProductCode) of the release media."
		}
		$info
	}

	$keys = Get-FileKeys $msi
	$current = [version] $property.ProductVersion
	$applied = @()

	foreach ($patch in $patches | Sort-Object Sequence) {
		if (-not (Test-SameBuild $patch.TargetVersion $current)) {
			throw "$($patch.Name) targets $($patch.TargetVersion). The files are $current."
		}

		Write-Host "Apply $($patch.Name) ($($patch.TargetVersion) to $($patch.UpdatedVersion ?? $patch.TargetVersion))"

		$cabinetFolder = Join-Path $Folder "cabinet-$($patch.Sequence)"
		$cabinets = @(Get-ArchiveEntry $patch.Path | Where-Object { $_ -match '^PCW_CAB_[^\\]+$' })
		foreach ($cabinet in $cabinets) {
			$null = Invoke-SevenZip @('e', $patch.Path, "-o$cabinetFolder", '-y', $cabinet)
			$null = Invoke-SevenZip (@('e', (Join-Path $cabinetFolder $cabinet), "-o$cabinetFolder", '-y') + @($keys.Values))
		}

		foreach ($path in $keys.Keys) {
			$patchFile = Join-Path $cabinetFolder $keys[$path]
			if (-not (Test-Path -LiteralPath $patchFile)) {
				# The patch does not change this file.
				continue
			}

			$file = Join-Path $Tree $mediaRoot $path
			$header = [System.Text.Encoding]::ASCII.GetString([System.IO.File]::ReadAllBytes($patchFile), 0, 4)

			if ($header -eq 'PA19') {
				$newFile = "$file.new"
				if (-not [InventorApi.MsPatch]::ApplyPatchToFileW($patchFile, $file, $newFile, 0)) {
					$code = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
					throw "The delta of $($patch.Name) does not apply to '$path' (Win32 error $code)."
				}
				Move-Item -LiteralPath $newFile -Destination $file -Force
			}
			else {
				# A complete file.
				Copy-Item -LiteralPath $patchFile -Destination $file -Force
			}
		}

		if ($patch.UpdatedVersion) {
			$current = $patch.UpdatedVersion
		}
		$applied += $patch.Name
	}

	return $applied
}

function Get-PackageVersion([string] $Folder) {
	$iLogic = (Get-Item -LiteralPath (Join-Path $Folder 'Autodesk.iLogic.Interfaces.dll')).VersionInfo
	$interop = (Get-Item -LiteralPath (Join-Path $Folder 'Autodesk.Inventor.Interop.dll')).VersionInfo

	if ($interop.FileMajorPart -ne $iLogic.FileMajorPart) {
		throw "The interop ($($interop.FileVersion)) and iLogic ($($iLogic.FileVersion)) are from different releases."
	}

	# Software version 24 is Inventor 2020. A minor of 40 is update 4, and an older minor of 1 is update 1.
	$year = $iLogic.FileMajorPart + 1996
	$minor = $iLogic.FileMinorPart
	$update = $minor -ge 10 ? [int][math]::Floor($minor / 10) : $minor
	$patch = $iLogic.FileBuildPart % 100

	return "$year.$update.$patch"
}

$sevenZip = Get-SevenZip
$work = Join-Path $WorkFolder "inventor-api-$([guid]::NewGuid().ToString('N'))"
$null = New-Item -ItemType Directory -Path $work

try {
	$mediaPath = Get-SourceFile $Media $work
	$tree = Join-Path $work 'media'
	Expand-Media $mediaPath $tree

	$patches = @()
	if ($Update) {
		if ([System.IO.Path]::GetExtension($mediaPath) -ne '.7z') {
			throw 'An update needs a .7z release media, which holds Inventor.msi.'
		}

		$updatePath = Get-SourceFile $Update $work
		$patches = Install-UpdatePatch $updatePath $tree $work
	}

	$staging = Join-Path $work 'staging'
	$null = New-Item -ItemType Directory -Path $staging
	foreach ($file in $wantedFiles) {
		$path = Join-Path $tree $mediaRoot $installRoot $file.Folder $file.Name
		if (Test-Path -LiteralPath $path) {
			Copy-Item -LiteralPath $path -Destination (Join-Path $staging $file.Name)
		}
		elseif ($file.Required) {
			throw "The release media does not contain $($file.Folder)\$($file.Name)."
		}
	}

	Get-ChildItem -LiteralPath $staging -Filter '*.dll' | ForEach-Object { Assert-AutodeskSignature $_.FullName }

	$packageVersion = $Version ? $Version : (Get-PackageVersion $staging)
	$release = $packageVersion.Split('.')[0]

	if ($release -notin $manifest.releases.PSObject.Properties.Name) {
		throw "Inventor $release is not in the releases of Packages.json."
	}

	# One folder for each release: the newest update.
	$sameRelease = @(Get-ChildItem -LiteralPath $contentFolder -Directory -ErrorAction SilentlyContinue |
			Where-Object Name -Match "^$release\.\d+\.\d+$")
	$newer = @($sameRelease | Where-Object { [version] $_.Name -gt [version] $packageVersion })
	if ($newer.Count -gt 0) {
		throw "Source/Content/ holds $($newer.Name -join ', '), which is newer than $packageVersion."
	}

	$target = Join-Path $contentFolder $packageVersion
	if ((Test-Path -LiteralPath $target) -and -not $Force) {
		throw "'$target' exists. Use -Force to replace it."
	}

	foreach ($folder in $sameRelease) {
		Remove-Item -LiteralPath $folder.FullName -Recurse -Force
	}

	$null = New-Item -ItemType Directory -Path $target -Force
	Copy-Item -Path (Join-Path $staging '*') -Destination $target

	[pscustomobject]@{
		Version = $packageVersion
		Files   = @(Get-ChildItem -LiteralPath $target -File).Count
		Patches = $patches -join ', '
		Removed = @($sameRelease.Name | Where-Object { $_ -ne $packageVersion }) -join ', '
	}
}
finally {
	[System.GC]::Collect()
	[System.GC]::WaitForPendingFinalizers()
	Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
