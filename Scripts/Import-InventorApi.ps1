#Requires -Version 7.0

<#
.SYNOPSIS
	Copies the Inventor API files into Source/Content/<version>/ from Autodesk installer files.

.DESCRIPTION
	Reads the release media of an Inventor release, an Inventor update, or both. Installs nothing and runs no
	Autodesk program. Extracts only the files that Packages.json names. The files stay byte for byte as Autodesk
	supplies them.

	- The release media gives the release (RTM) files. For 2025 and later it is the .7z archive of the direct
	  download. For older releases it is a .zip file of the installer media.
	- From 2027, the release media and each update hold the complete files in .adix packages (ZIP files). An update
	  then needs no release media.
	- Before 2027, an update .exe holds Windows Installer patches (.msp). Most API files in a patch are binary
	  deltas (PA19). The script applies them to the RTM files of the release media with ApplyPatchToFileW, in the
	  sequence of the patches. A patch must target the RTM version or the result of the patch before it.

	A source can be a file or an https URL on an autodesk.com host. Read Docs/Autodesk-Installers.md for the links.

	Each .dll must have a valid Autodesk signature. The package version is <product year>.<update>.<patch>. It
	comes from the newest file version of the package DLLs.

	Source/Content/ keeps two folders for each release: the RTM (<year>.0.0) and the newest update. An update import
	removes an older update folder of the same release, and stops if a newer update folder exists. It keeps the RTM
	folder. An RTM import removes no other folder.

	Needs Windows (Windows Installer and mspatcha.dll) and 7-Zip (7z.exe in PATH or in Program Files).

.PARAMETER Media
	The release media: a .7z archive (2025 and later) or a .zip file (older releases). A path or a URL. Not
	necessary with an update of 2027 or later.

.PARAMETER Update
	An Inventor update .exe. A path or a URL. Before 2027, it needs the .7z release media, or -Base.

.PARAMETER Base
	A folder with the RTM files of the release, in place of -Media (ex. Source/Content/2024.0.0). Use it for 2024: its
	release media is a self-extracting format that the script cannot read. A delta of the update applies only to its
	exact RTM file, so a wrong base file stops the import. Without -Update, the import copies the base files (ex. to
	restore the 2024.0.0 folder from a folder that Git history gives).

.PARAMETER Version
	Replaces the version that the script reads from the files.

.PARAMETER WorkFolder
	The folder for downloads and temporary files. The default is the temporary folder. The script removes its
	files from it at the end.

.PARAMETER Force
	Replaces a Source/Content/<version>/ folder that exists.

.EXAMPLE
	./Scripts/Import-InventorApi.ps1 -Media 'https://efulfillment.autodesk.com/…/Inventor_Professional_2026_English_Win_64bit_db_002_002.7z' -Update 'https://up1.autodesk.com/prd/2026/INVPROSA/…/Inventor_2026.1_Update.exe'

.EXAMPLE
	./Scripts/Import-InventorApi.ps1 -Update 'https://up1.autodesk.com/prd/2027/INVPROSA/…/Inventor_2027.2_Update.exe'

.EXAMPLE
	./Scripts/Import-InventorApi.ps1 -Base 'Source/Content/2024.0.0' -Update 'https://up1.autodesk.com/prd/2024/INVPROSA/…/Inventor_2024.5_Update.exe'

.EXAMPLE
	./Scripts/Import-InventorApi.ps1 -Media "$env:USERPROFILE\Downloads\Inventor_2021.zip"
#>
[CmdletBinding()]
param(
	[string] $Media,

	[string] $Update,

	[string] $Base,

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

# Before 2027, the release media holds the installed tree of Inventor under this path. The import puts the files of
# an .adix package (2027 and later) in the same place.
$mediaRoot = 'x64\INV'
$installRoot = 'PF\ADSK\INV'
$adixPackage = 'x64\InvCore\InvCore.adix'

# The files to look for: each DLL, and the XML documentation beside it when there is one.
$wantedFiles = foreach ($package in $manifest.packages) {
	$releaseFolder = $package.folder.Replace('/', '\')
	[pscustomobject]@{ Folder = $releaseFolder; Name = "$($package.assembly).dll"; Required = $true }
	[pscustomobject]@{ Folder = $releaseFolder; Name = "$($package.assembly).xml"; Required = $package.xml }
}

function Get-SevenZip {
	$sevenZipCommand = Get-Command 7z -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
	if ($sevenZipCommand) {
		return $sevenZipCommand.Source
	}

	$defaultPath = Join-Path $env:ProgramFiles '7-Zip' '7z.exe'
	if (Test-Path -LiteralPath $defaultPath) {
		return $defaultPath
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

function Test-Url([string] $Value) {
	$Value -match '^[a-z]+://'
}

function Assert-AutodeskUri([uri] $Uri) {
	if ($Uri.Scheme -ne 'https' -or -not ($Uri.Host -eq 'autodesk.com' -or $Uri.Host.EndsWith('.autodesk.com'))) {
		throw "'$Uri' is not an https URL on an autodesk.com host."
	}
}

function Get-SourceFile([string] $Source, [string] $DownloadFolder) {
	if (-not (Test-Url $Source)) {
		return (Resolve-Path -LiteralPath $Source).ProviderPath
	}

	$sourceUri = [uri] $Source
	Assert-AutodeskUri $sourceUri

	$downloadPath = Join-Path $DownloadFolder ([System.IO.Path]::GetFileName($sourceUri.AbsolutePath))
	Write-Host "Download $($sourceUri.AbsoluteUri)"

	# The script follows the redirects itself, so each host gets the same check. The total time has no limit, but a
	# connection that sends no data for $idleTimeout stops the download.
	$idleTimeout = [timespan]::FromMinutes(2)
	$httpHandler = [System.Net.Http.SocketsHttpHandler]::new()
	$httpHandler.AllowAutoRedirect = $false
	$httpHandler.ConnectTimeout = [timespan]::FromMinutes(1)
	$httpClient = [System.Net.Http.HttpClient]::new($httpHandler)
	$httpClient.Timeout = [System.Threading.Timeout]::InfiniteTimeSpan
	$httpResponse = $null
	$cancellation = [System.Threading.CancellationTokenSource]::new()

	try {
		for ($redirectCount = 0; ; $redirectCount++) {
			$cancellation.CancelAfter($idleTimeout)
			$httpResponse = $httpClient.GetAsync($sourceUri, [System.Net.Http.HttpCompletionOption]::ResponseHeadersRead, $cancellation.Token).GetAwaiter().GetResult()
			$statusCode = [int] $httpResponse.StatusCode
			if ($statusCode -lt 300 -or $statusCode -ge 400) {
				break
			}

			$redirectLocation = $httpResponse.Headers.Location
			$httpResponse.Dispose()
			$httpResponse = $null
			if (-not $redirectLocation -or $redirectCount -ge 10) {
				throw "'$Source' gives more than 10 redirects, or a redirect without a location."
			}

			$sourceUri = $redirectLocation.IsAbsoluteUri ? $redirectLocation : [uri]::new($sourceUri, $redirectLocation)
			Assert-AutodeskUri $sourceUri
		}

		$null = $httpResponse.EnsureSuccessStatusCode()
		$expectedLength = $httpResponse.Content.Headers.ContentLength
		$responseStream = $httpResponse.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
		$fileStream = [System.IO.File]::Create($downloadPath)
		try {
			$buffer = [byte[]]::new(1MB)
			while ($true) {
				$cancellation.CancelAfter($idleTimeout)
				$bytesRead = $responseStream.ReadAsync($buffer, 0, $buffer.Length, $cancellation.Token).GetAwaiter().GetResult()
				if ($bytesRead -eq 0) {
					break
				}
				$fileStream.Write($buffer, 0, $bytesRead)
			}
			$bytesWritten = $fileStream.Length
		}
		finally {
			$fileStream.Dispose()
			$responseStream.Dispose()
		}

		if ($null -ne $expectedLength -and $bytesWritten -ne $expectedLength) {
			throw "The download of '$Source' stopped at $bytesWritten of $expectedLength bytes."
		}
	}
	catch {
		if ($cancellation.IsCancellationRequested) {
			throw "The download of '$Source' received no data for $($idleTimeout.TotalMinutes) minutes."
		}
		throw
	}
	finally {
		if ($httpResponse) {
			$httpResponse.Dispose()
		}
		$cancellation.Dispose()
		$httpClient.Dispose()
	}

	return $downloadPath
}

function Get-FileVersion([string] $Path) {
	$versionInfo = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($Path)
	[version]::new($versionInfo.FileMajorPart, $versionInfo.FileMinorPart, $versionInfo.FileBuildPart, $versionInfo.FilePrivatePart)
}

# A file in a patch cabinet is a binary delta (PA19) or a complete file.
function Test-PatchDelta([string] $Path) {
	$header = [byte[]]::new(4)
	$fileStream = [System.IO.File]::OpenRead($Path)
	try {
		$bytesRead = $fileStream.Read($header, 0, 4)
	}
	finally {
		$fileStream.Dispose()
	}

	$bytesRead -eq 4 -and [System.Text.Encoding]::ASCII.GetString($header) -eq 'PA19'
}

function Assert-AutodeskSignature([string] $Path) {
	$signature = Get-AuthenticodeSignature -LiteralPath $Path
	$isAutodesk = $signature.Status -eq 'Valid' -and $signature.SignerCertificate.Subject -match 'O="Autodesk, Inc\."'

	if (-not $isAutodesk) {
		throw "'$(Split-Path -Leaf $Path)' does not have a valid Autodesk signature (status: $($signature.Status))."
	}
}

# Windows Installer through its COM API. The database opens read only.
function Get-MsiRows([string] $DatabasePath, [string] $Query) {
	$installer = New-Object -ComObject WindowsInstaller.Installer
	$database = $installer.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $installer, @($DatabasePath, 0))
	$view = $database.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $database, @($Query))
	$null = $view.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $view, $null)

	try {
		while ($record = $view.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $view, $null)) {
			$columnCount = $record.GetType().InvokeMember('FieldCount', 'GetProperty', $null, $record, $null)
			, @(foreach ($column in 1..$columnCount) {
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
	$patchXml = [xml] $installer.GetType().InvokeMember('ExtractPatchXMLData', 'InvokeMethod', $null, $installer, @($Path))
	$targetProduct = $patchXml.MsiPatch.TargetProduct

	[pscustomobject]@{
		Path           = $Path
		Name           = Split-Path -Leaf $Path
		ProductCode    = $targetProduct.TargetProductCode.'#text'
		TargetVersion  = [version] $targetProduct.TargetVersion.'#text'
		UpdatedVersion = $targetProduct['UpdatedVersion'] ? [version] $targetProduct.UpdatedVersion : $null
		Sequence       = [version] $patchXml.MsiPatch.SequenceData.Sequence
	}
}

# Windows Installer compares the target version by major, minor, and build (MajorMinorUpdate).
function Test-SameBuild([version] $FirstVersion, [version] $SecondVersion) {
	$FirstVersion.Major -eq $SecondVersion.Major -and $FirstVersion.Minor -eq $SecondVersion.Minor -and $FirstVersion.Build -eq $SecondVersion.Build
}

# The File key of each wanted file. A patch cabinet names its files by these keys. The same file name can occur in
# more than one folder, so the key comes from the folder of the File, Component, and Directory tables.
function Get-FileKeys([string] $MsiPath) {
	$directories = @{}
	foreach ($directoryRow in Get-MsiRows $MsiPath 'SELECT `Directory`,`Directory_Parent`,`DefaultDir` FROM `Directory`') {
		# DefaultDir is "[short|]long", or "target:source". The administrative image uses the source name.
		$sourceName = ($directoryRow[2] -split ':')[-1]
		$directories[$directoryRow[0]] = @{ Parent = $directoryRow[1]; Name = ($sourceName -split '\|')[-1] }
	}

	$components = @{}
	foreach ($componentRow in Get-MsiRows $MsiPath 'SELECT `Component`,`Directory_` FROM `Component`') {
		$components[$componentRow[0]] = $componentRow[1]
	}

	$fileKeysByPath = @{}
	foreach ($fileRow in Get-MsiRows $MsiPath 'SELECT `File`,`Component_`,`FileName` FROM `File`') {
		$fileName = ($fileRow[2] -split '\|')[-1]
		if ($fileName -notin $wantedFiles.Name) {
			continue
		}

		$pathParts = @()
		$directoryId = $components[$fileRow[1]]
		while ($directoryId -and $directories.ContainsKey($directoryId)) {
			$directoryEntry = $directories[$directoryId]
			if ($directoryEntry.Parent -and $directoryEntry.Name -ne '.') {
				$pathParts = , $directoryEntry.Name + $pathParts
			}
			$directoryId = $directoryEntry.Parent
		}

		$filePath = (($pathParts + $fileName) -join '\')
		if ($fileKeysByPath.ContainsKey($filePath)) {
			throw "Inventor.msi has more than one file at '$filePath'."
		}

		$fileKeysByPath[$filePath] = $fileRow[0]
	}

	$wantedFileKeys = @{}
	foreach ($wantedFile in $wantedFiles) {
		$filePath = "$installRoot\$($wantedFile.Folder)\$($wantedFile.Name)"
		if ($fileKeysByPath.ContainsKey($filePath)) {
			$wantedFileKeys[$filePath] = $fileKeysByPath[$filePath]
		}
	}

	return $wantedFileKeys
}

function Test-AdixArchive([string] $ArchivePath) {
	@(Get-ArchiveEntry $ArchivePath) -contains $adixPackage
}

# From 2027, Inventor comes in .adix packages: ZIP files with the complete files under
# VFS\ProgramFilesX64\Autodesk\Inventor <year>\. Extracts the wanted files of InvCore.adix to
# <OutputFolder>\x64\INV\PF\ADSK\INV\..., the same place as the files of a release media before 2027.
function Expand-AdixPackage([string] $ArchivePath, [string] $OutputFolder, [string] $WorkPath) {
	$packageFolder = Join-Path $WorkPath 'adix'
	$null = Invoke-SevenZip @('e', $ArchivePath, "-o$packageFolder", '-y', $adixPackage)
	$packagePath = Join-Path $packageFolder (Split-Path -Leaf $adixPackage)

	$zipArchive = [System.IO.Compression.ZipFile]::OpenRead($packagePath)
	try {
		# The entry names are URL encoded (ex. %20 for a space).
		$entriesByPath = @{}
		foreach ($zipEntry in $zipArchive.Entries) {
			$decodedPath = [uri]::UnescapeDataString($zipEntry.FullName).Replace('/', '\')
			if ($decodedPath -match '^VFS\\ProgramFilesX64\\Autodesk\\Inventor \d{4}\\(.+)$') {
				if ($entriesByPath.ContainsKey($Matches[1])) {
					throw "$(Split-Path -Leaf $adixPackage) holds more than one '$($Matches[1])'."
				}
				$entriesByPath[$Matches[1]] = $zipEntry
			}
		}

		foreach ($wantedFile in $wantedFiles) {
			$matchingEntry = $entriesByPath["$($wantedFile.Folder)\$($wantedFile.Name)"]
			if ($matchingEntry) {
				# The destination name comes from Packages.json, never from the zip entry.
				$targetPath = Join-Path $OutputFolder $mediaRoot $installRoot $wantedFile.Folder $wantedFile.Name
				$null = New-Item -ItemType Directory -Force (Split-Path $targetPath)
				[System.IO.Compression.ZipFileExtensions]::ExtractToFile($matchingEntry, $targetPath)
			}
		}
	}
	finally {
		$zipArchive.Dispose()
	}
}

# Extracts the wanted files of the release media to <OutputFolder>\x64\INV\PF\ADSK\INV\..., and Inventor.msi from a .7z
# before 2027.
function Expand-Media([string] $MediaPath, [string] $OutputFolder, [string] $WorkPath) {
	$extension = [System.IO.Path]::GetExtension($MediaPath)

	if ($extension -eq '.7z' -and (Test-AdixArchive $MediaPath)) {
		Expand-AdixPackage $MediaPath $OutputFolder $WorkPath
		return
	}

	if ($extension -eq '.7z') {
		$archiveEntries = @("$mediaRoot\Inventor.msi") + @($wantedFiles | ForEach-Object { "$mediaRoot\$installRoot\$($_.Folder)\$($_.Name)" })
		$null = Invoke-SevenZip (@('x', $MediaPath, "-o$OutputFolder", '-y') + $archiveEntries)
		return
	}

	if ($extension -ne '.zip') {
		throw "'$MediaPath' is not a .7z or .zip release media."
	}

	$zipArchive = [System.IO.Compression.ZipFile]::OpenRead($MediaPath)
	try {
		foreach ($wantedFile in $wantedFiles) {
			# The full suffix excludes the older interop copies.
			$entrySuffix = "/$mediaRoot/$installRoot/$($wantedFile.Folder)/$($wantedFile.Name)".Replace('\', '/')
			$matchingEntries = @($zipArchive.Entries | Where-Object {
					$_.FullName.Replace('\', '/').EndsWith($entrySuffix, [StringComparison]::OrdinalIgnoreCase)
				})

			if ($matchingEntries.Count -gt 1) {
				throw "'$MediaPath' holds more than one '$($wantedFile.Name)'."
			}

			if ($matchingEntries.Count -eq 1) {
				# The destination name comes from Packages.json, never from the zip entry.
				$targetPath = Join-Path $OutputFolder $mediaRoot $installRoot $wantedFile.Folder $wantedFile.Name
				$null = New-Item -ItemType Directory -Force (Split-Path $targetPath)
				[System.IO.Compression.ZipFileExtensions]::ExtractToFile($matchingEntries[0], $targetPath)
			}
		}
	}
	finally {
		$zipArchive.Dispose()
	}
}

# Replaces a file with the result of the patch. The candidates are the cabinet files for it: a delta (PA19) applies only
# to its exact base file, so the first delta that applies is the correct one. With no delta, one complete file must
# be there.
function Update-PatchedFile([string[]] $CandidateFiles, [string] $TargetFile, [string] $FilePath, [string] $PatchName) {
	if ($CandidateFiles.Count -eq 0) {
		# The patch does not change this file.
		return
	}

	$deltaFiles = @($CandidateFiles | Where-Object { Test-PatchDelta $_ })
	$newTargetFile = "$TargetFile.new"
	$win32Error = 0
	foreach ($deltaFile in $deltaFiles) {
		if ([InventorApi.MsPatch]::ApplyPatchToFileW($deltaFile, $TargetFile, $newTargetFile, 0)) {
			Move-Item -LiteralPath $newTargetFile -Destination $TargetFile -Force
			return
		}
		$win32Error = [System.Runtime.InteropServices.Marshal]::GetLastWin32Error()
	}
	if ($deltaFiles.Count -gt 0) {
		throw "No delta of $PatchName applies to '$FilePath' (Win32 error $win32Error). The base file is not the file that the patch targets."
	}

	$completeFiles = @($CandidateFiles | Where-Object { -not (Test-PatchDelta $_) })
	if ($completeFiles.Count -gt 1) {
		throw "$PatchName holds more than one complete '$(Split-Path -Leaf $FilePath)', and no delta for it."
	}
	Copy-Item -LiteralPath $completeFiles[0] -Destination $TargetFile -Force
}

# Applies the patches of an update .exe to the RTM files in <MediaTree>\x64\INV\PF\ADSK\INV\...
# With Inventor.msi (the release media of 2025 and 2026), its tables map the cabinet keys to folders. Without it (the
# RTM files of -Base, for 2024), the keys are matched by file name (ex. _Autodesk.iLogic.Types.dll_<GUID>).
function Install-UpdatePatch([string] $UpdatePath, [string] $MediaTree, [string] $WorkPath) {
	Assert-AutodeskSignature $UpdatePath

	$msiPath = Join-Path $MediaTree $mediaRoot 'Inventor.msi'
	$hasMsi = Test-Path -LiteralPath $msiPath

	$patchNames = @(Get-ArchiveEntry $UpdatePath | Where-Object { $_ -match '^x64\\INV\\Inventor\.[\d.]+\.msp$' })
	if ($patchNames.Count -eq 0) {
		throw "'$(Split-Path -Leaf $UpdatePath)' holds no x64\INV\Inventor.<version>.msp."
	}

	$patchFolder = Join-Path $WorkPath 'patches'
	$null = Invoke-SevenZip (@('e', $UpdatePath, "-o$patchFolder", '-y') + $patchNames)

	$patches = @(foreach ($patchName in $patchNames) {
			Get-PatchInfo (Join-Path $patchFolder (Split-Path -Leaf $patchName))
		})
	$productCodes = @($patches.ProductCode | Sort-Object -Unique)
	if ($productCodes.Count -ne 1) {
		throw "The patches of $(Split-Path -Leaf $UpdatePath) are for more than one product: $($productCodes -join ', ')."
	}

	$wantedPaths = @($wantedFiles | ForEach-Object { "$installRoot\$($_.Folder)\$($_.Name)" } | Where-Object {
			Test-Path -LiteralPath (Join-Path $MediaTree $mediaRoot $_)
		})

	$fileKeys = $null
	if ($hasMsi) {
		$productProperties = @{}
		foreach ($propertyRow in Get-MsiRows $msiPath "SELECT ``Property``,``Value`` FROM ``Property`` WHERE ``Property``='ProductCode' OR ``Property``='ProductVersion'") {
			$productProperties[$propertyRow[0]] = $propertyRow[1]
		}
		if ($productCodes[0] -ne $productProperties.ProductCode) {
			throw "The patches are for product $($productCodes[0]), not $($productProperties.ProductCode) of the release media."
		}

		$fileKeys = Get-FileKeys $msiPath

		# A wanted file without a key would keep its RTM bytes and get the version of the update.
		$filesWithoutKey = @($wantedPaths | Where-Object { -not $fileKeys.ContainsKey($_) })
		if ($filesWithoutKey.Count -gt 0) {
			throw "Inventor.msi has no File key for $($filesWithoutKey -join ', ')."
		}
	}

	# The versions before the patches. A DLL with the iLogic version in the release media must have it after the
	# patches too. The interop of 2025 and older has its own version, so the check does not include it.
	$dllPaths = @($wantedPaths | Where-Object { $_ -like '*.dll' })
	$iLogicInterfacesPath = @($dllPaths | Where-Object { (Split-Path -Leaf $_) -eq 'Autodesk.iLogic.Interfaces.dll' })
	if ($iLogicInterfacesPath.Count -ne 1) {
		throw 'The release media does not contain Autodesk.iLogic.Interfaces.dll.'
	}
	$iLogicInterfacesPath = $iLogicInterfacesPath[0]
	$releaseMediaVersions = @{}
	foreach ($dllPath in $dllPaths) {
		$releaseMediaVersions[$dllPath] = Get-FileVersion (Join-Path $MediaTree $mediaRoot $dllPath)
	}

	# Without Inventor.msi, the RTM version is the version of Autodesk.iLogic.Interfaces.dll in -Base. The first patch
	# must target it.
	$currentVersion = $hasMsi ? [version] $productProperties.ProductVersion : $releaseMediaVersions[$iLogicInterfacesPath]
	$wantedNames = @($wantedPaths | ForEach-Object { Split-Path -Leaf $_ })
	$appliedPatches = @()

	foreach ($patch in $patches | Sort-Object Sequence) {
		if (-not (Test-SameBuild $patch.TargetVersion $currentVersion)) {
			throw "$($patch.Name) targets $($patch.TargetVersion). The files are $currentVersion."
		}

		Write-Host "Apply $($patch.Name) ($($patch.TargetVersion) to $($patch.UpdatedVersion ?? $patch.TargetVersion))"

		$cabinetFolder = Join-Path $WorkPath "cabinet-$($patch.Sequence)"
		$cabinets = @(Get-ArchiveEntry $patch.Path | Where-Object { $_ -match '^PCW_CAB_[^\\]+$' })
		foreach ($cabinet in $cabinets) {
			$null = Invoke-SevenZip @('e', $patch.Path, "-o$cabinetFolder", '-y', $cabinet)
			$cabinetPath = Join-Path $cabinetFolder $cabinet
			$entryNames = $hasMsi ? @($fileKeys.Values) : @(Get-ArchiveEntry $cabinetPath | Where-Object {
					$_ -match '^_(.+)_[0-9A-F]{8}(_[0-9A-F]{4}){3}_[0-9A-F]{12}$' -and $Matches[1] -in $wantedNames
				})
			if ($entryNames.Count -gt 0) {
				$null = Invoke-SevenZip (@('e', $cabinetPath, "-o$cabinetFolder", '-y') + $entryNames)
			}
		}

		foreach ($filePath in $wantedPaths) {
			if ($hasMsi) {
				$candidateFiles = @(Join-Path $cabinetFolder $fileKeys[$filePath] | Where-Object { Test-Path -LiteralPath $_ })
			}
			else {
				$keyPattern = '^_' + [regex]::Escape((Split-Path -Leaf $filePath)) + '_[0-9A-F]{8}(_[0-9A-F]{4}){3}_[0-9A-F]{12}$'
				$candidateFiles = @(Get-ChildItem -LiteralPath $cabinetFolder -File -ErrorAction SilentlyContinue |
						Where-Object Name -Match $keyPattern |
						ForEach-Object FullName)
			}

			Update-PatchedFile $candidateFiles (Join-Path $MediaTree $mediaRoot $filePath) $filePath $patch.Name
		}

		# An update (a new minor version) changes the iLogic files. If the file did not change, the patch can have it
		# under a File key that the release media does not have.
		if ($patch.UpdatedVersion -and $patch.UpdatedVersion.Minor -ne $patch.TargetVersion.Minor) {
			$iLogicInterfacesVersion = Get-FileVersion (Join-Path $MediaTree $mediaRoot $iLogicInterfacesPath)
			if (-not (Test-SameBuild $iLogicInterfacesVersion $patch.UpdatedVersion)) {
				throw "$($patch.Name) updates Inventor to $($patch.UpdatedVersion), but Autodesk.iLogic.Interfaces.dll is $iLogicInterfacesVersion."
			}
		}

		if ($patch.UpdatedVersion) {
			$currentVersion = $patch.UpdatedVersion
		}
		$appliedPatches += $patch.Name
	}

	# A hotfix (a double-dot update) can make some DLLs newer than Autodesk.iLogic.Interfaces.dll (ex. 2026.4.1 gives
	# Autodesk.iLogic.Runtime.dll 30.40.43501.3). A DLL that stayed older did not get its update.
	$iLogicInterfacesVersion = Get-FileVersion (Join-Path $MediaTree $mediaRoot $iLogicInterfacesPath)
	foreach ($dllPath in $dllPaths | Where-Object { $releaseMediaVersions[$_] -eq $releaseMediaVersions[$iLogicInterfacesPath] }) {
		$patchedDllVersion = Get-FileVersion (Join-Path $MediaTree $mediaRoot $dllPath)
		if ($patchedDllVersion -lt $iLogicInterfacesVersion) {
			throw "'$dllPath' is $patchedDllVersion, older than Autodesk.iLogic.Interfaces.dll $iLogicInterfacesVersion. In the release media, both were $($releaseMediaVersions[$iLogicInterfacesPath])."
		}
	}

	return $appliedPatches
}

function Get-PackageVersion([string] $StagingFolder) {
	$iLogicVersionInfo = (Get-Item -LiteralPath (Join-Path $StagingFolder 'Autodesk.iLogic.Interfaces.dll')).VersionInfo
	$interopVersionInfo = (Get-Item -LiteralPath (Join-Path $StagingFolder 'Autodesk.Inventor.Interop.dll')).VersionInfo

	if ($interopVersionInfo.FileMajorPart -ne $iLogicVersionInfo.FileMajorPart) {
		throw "The interop ($($interopVersionInfo.FileVersion)) and iLogic ($($iLogicVersionInfo.FileVersion)) are from different releases."
	}

	# A hotfix can change only some DLLs, so the newest DLL of the release gives the version (ex. 30.40.43501 is
	# 2026.4.1). The interop of 2025 and earlier has a lower version of its own (ex. 29.3.0.0), so it never decides.
	$newestVersion = Get-ChildItem -LiteralPath $StagingFolder -Filter '*.dll' |
		ForEach-Object { Get-FileVersion $_.FullName } |
		Where-Object Major -eq $iLogicVersionInfo.FileMajorPart |
		Sort-Object -Descending |
		Select-Object -First 1

	# Software version 24 is Inventor 2020. A minor of 40 is update 4, and an older minor of 1 is update 1.
	$year = $newestVersion.Major + 1996
	$minorVersion = $newestVersion.Minor
	$update = $minorVersion -ge 10 ? [int][math]::Floor($minorVersion / 10) : $minorVersion
	$patch = $newestVersion.Build % 100

	return "$year.$update.$patch"
}

# Check the arguments before a download of several GB.
if (-not $Media -and -not $Update -and -not $Base) {
	throw 'Give -Media, -Update, or both, or -Base.'
}
if ($Base -and $Media) {
	throw 'Give -Base without -Media.'
}
if ($Base -and -not (Test-Path -LiteralPath $Base -PathType Container)) {
	throw "The base folder '$Base' does not exist."
}
if ($Media) {
	$mediaExtension = [System.IO.Path]::GetExtension((Test-Url $Media) ? ([uri] $Media).AbsolutePath : $Media)
	if ($mediaExtension -notin '.7z', '.zip') {
		throw "'$Media' is not a .7z or .zip release media."
	}
	if ($Update -and $mediaExtension -ne '.7z') {
		throw 'An update needs a .7z release media, which holds Inventor.msi.'
	}
}
foreach ($sourceValue in @($Media, $Update) | Where-Object { $_ -and (Test-Url $_) }) {
	Assert-AutodeskUri ([uri] $sourceValue)
}

$sevenZip = Get-SevenZip

# .NET and Windows Installer do not use the PowerShell location, so the work folder must be a full path.
$WorkFolder = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($WorkFolder)
$workPath = Join-Path $WorkFolder "inventor-api-$([guid]::NewGuid().ToString('N'))"
$null = New-Item -ItemType Directory -Path $workPath

try {
	$mediaTree = Join-Path $workPath 'media'
	$appliedPatches = @()
	$updatePath = $Update ? (Get-SourceFile $Update $workPath) : $null

	if ($updatePath -and (Test-AdixArchive $updatePath)) {
		# From 2027, an update holds the complete files, so the release media is not necessary.
		if ($Media -or $Base) {
			Write-Host "$(Split-Path -Leaf $updatePath) holds the complete files. The import does not use $($Media ? '-Media' : '-Base')."
		}
		Assert-AutodeskSignature $updatePath
		Expand-AdixPackage $updatePath $mediaTree $workPath
		$appliedPatches = @("$(Split-Path -Leaf $updatePath) (complete files)")
		$releaseFilesSource = 'Update'
	}
	else {
		if ($Base) {
			# Put the RTM files where the files of a release media go. The names come from Packages.json.
			foreach ($wantedFile in $wantedFiles) {
				$baseFile = Join-Path $Base $wantedFile.Name
				if (Test-Path -LiteralPath $baseFile) {
					$targetPath = Join-Path $mediaTree $mediaRoot $installRoot $wantedFile.Folder $wantedFile.Name
					$null = New-Item -ItemType Directory -Force (Split-Path $targetPath)
					Copy-Item -LiteralPath $baseFile -Destination $targetPath
				}
			}
			$releaseFilesSource = 'Base'
		}
		elseif (-not $Media) {
			throw "$(Split-Path -Leaf $updatePath) holds Windows Installer patches, which need the release media (-Media) or the RTM files (-Base)."
		}
		else {
			$mediaPath = Get-SourceFile $Media $workPath
			Expand-Media $mediaPath $mediaTree $workPath
			$releaseFilesSource = 'Media'
		}

		if ($updatePath) {
			$appliedPatches = Install-UpdatePatch $updatePath $mediaTree $workPath
		}
	}

	$stagingFolder = Join-Path $workPath 'staging'
	$null = New-Item -ItemType Directory -Path $stagingFolder
	foreach ($wantedFile in $wantedFiles) {
		$mediaFilePath = Join-Path $mediaTree $mediaRoot $installRoot $wantedFile.Folder $wantedFile.Name
		if (Test-Path -LiteralPath $mediaFilePath) {
			Copy-Item -LiteralPath $mediaFilePath -Destination (Join-Path $stagingFolder $wantedFile.Name)
		}
		elseif ($wantedFile.Required) {
			throw "The release media does not contain $($wantedFile.Folder)\$($wantedFile.Name)."
		}
	}

	Get-ChildItem -LiteralPath $stagingFolder -Filter '*.dll' | ForEach-Object { Assert-AutodeskSignature $_.FullName }

	$packageVersion = $Version ? $Version : (Get-PackageVersion $stagingFolder)
	$releaseYear = $packageVersion.Split('.')[0]

	if ($releaseYear -notin $manifest.releases.PSObject.Properties.Name) {
		throw "Inventor $releaseYear is not in the releases of Packages.json."
	}

	# Two folders for each release: the RTM (<year>.0.0) and the newest update. An RTM import keeps the update folder,
	# and an update import keeps the RTM folder.
	$targetFolder = Join-Path $contentFolder $packageVersion
	if ((Test-Path -LiteralPath $targetFolder) -and -not $Force) {
		throw "'$targetFolder' exists. Use -Force to replace it."
	}

	$isReleaseVersion = $packageVersion -eq "$releaseYear.0.0"
	$updateFolders = @(Get-ChildItem -LiteralPath $contentFolder -Directory -ErrorAction SilentlyContinue |
			Where-Object Name -Match "^$releaseYear\.\d+\.\d+$" |
			Where-Object Name -NE "$releaseYear.0.0")
	if (-not $isReleaseVersion) {
		$newerFolders = @($updateFolders | Where-Object { [version] $_.Name -gt [version] $packageVersion })
		if ($newerFolders.Count -gt 0) {
			throw "Source/Content/ holds $($newerFolders.Name -join ', '), which is newer than $packageVersion."
		}
	}

	$replacedFolders = @(
		Get-Item -LiteralPath $targetFolder -ErrorAction SilentlyContinue
		if (-not $isReleaseVersion) {
			$updateFolders | Where-Object Name -NE $packageVersion
		}
	)
	foreach ($replacedFolder in $replacedFolders) {
		Remove-Item -LiteralPath $replacedFolder.FullName -Recurse -Force
	}

	$null = New-Item -ItemType Directory -Path $targetFolder -Force
	Copy-Item -Path (Join-Path $stagingFolder '*') -Destination $targetFolder

	# ReleaseFiles tells which input gave the files before the patches: Media, Base, or Update (the complete files of
	# an .adix update).
	[pscustomobject]@{
		Version      = $packageVersion
		ReleaseFiles = $releaseFilesSource
		Files        = @(Get-ChildItem -LiteralPath $targetFolder -File).Count
		Patches      = $appliedPatches -join ', '
		Removed      = @($replacedFolders | Where-Object Name -NE $packageVersion | ForEach-Object Name) -join ', '
	}
}
finally {
	[System.GC]::Collect()
	[System.GC]::WaitForPendingFinalizers()
	Remove-Item -LiteralPath $workPath -Recurse -Force -ErrorAction SilentlyContinue
}
