# Development

How to build the packages and add an Inventor release or update. To publish them, read
[Publishing](Publishing.md). For the Autodesk download links and installer formats, read
[Autodesk Inventor installers](Autodesk-Installers.md).

## Requirements

- Windows.
- [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows).
- The .NET 10 SDK.
- [7-Zip](https://www.7-zip.org/), to run the import. The GitHub Windows runners have it.

## Repository layout

| Path | Contents |
| --- | --- |
| `Packages.json` | The packages, their dependencies, and the framework of each release. Their order is the build order. |
| `Scripts/` | The import and build scripts |
| `Source/` | The pack project |
| `Source/Content/` | The Autodesk files, two folders for each release (the RTM and the newest update) |
| `.nuget/` | The icon of the packages |
| `.github/workflows/` | The manual Import and Release workflows, the Build workflow for pull requests, and the weekly Track Updates workflow |
| `artifacts/` | The built packages. Not in Git. |

## Build the packages

Build the packages from `Source/Content/<version>/` into `artifacts/packages/`:

```powershell
./Scripts/Build-Packages.ps1
```

To build one version as a prerelease:

```powershell
./Scripts/Build-Packages.ps1 -Version 2027.2.0 -Suffix beta.1
```

The pack project maps the source folder to the package folder with one item:

```xml
<Content Include="Content\$(ContentVersion)\$(LibraryName).*" PackagePath="ref\$(TargetFramework)\" />
```

## Test a package

Add the output folder as a package source in the `nuget.config` of a test project:

```xml
<configuration>
	<packageSources>
		<add key="inventor-api" value="<path to this repository>\artifacts\packages" />
	</packageSources>
</configuration>
```

Restore into an isolated package folder (`dotnet build --packages <temporary folder>`). If you use the global
cache and build the same version again, NuGet keeps the old copy: delete
`%USERPROFILE%\.nuget\packages\tylerwarner.inventor.api.*` before the next restore.

## Add a release or an update

`Source/Content/` keeps two folders for each release: the RTM (`<year>.0.0`) and the newest update. The RTM
packages let an add-in load in each update of a release. The import gets the files from the Autodesk download links, installs nothing, and runs no Autodesk program. [Autodesk Inventor installers](Autodesk-Installers.md)
tells where to find the links and how the import uses them.

### Find new updates

The **Track Updates** workflow runs each Sunday (and by hand). It reads the public
[Inventor release notes](https://help.autodesk.com/cloudhelp/2026/ENU/Inventor-ReleaseNotes/files/Inventor_ReleaseNotes_updates_html.html)
of each supported release, and of the next release. For each update that is newer than its folder in
`Source/Content/`, it opens an issue (ex. "Update the Inventor 2026 packages to 2026.5.0") with the release notes
link. It skips an issue that has the same title, also a closed one.

The release notes give no download link, so the workflow imports nothing. Find the link, run the Import workflow, and
close the issue after the release. If Autodesk changes the release notes pages, the workflow fails and does not report
"up to date": update `Scripts/Find-InventorUpdate.ps1`.

To check on your computer, without an issue:

```powershell
./Scripts/Find-InventorUpdate.ps1
```

### Run the Import workflow

Select **Actions**, **Import**, and **Run workflow**, and give the URLs of the release:

| Release | media | update | base |
| --- | --- | --- | --- |
| 2027 and later | Only for the RTM files: the update holds the complete files | The update `.exe` | - |
| 2025 and 2026 | The `.7z` (the second file of the direct download) | The update `.exe` | - |
| 2024 | - | The update `.exe` | `Source/Content/2024.0.0`. The 2024 media is a format that the import cannot read. |

Leave **update** empty to import the release (RTM) files. **force** replaces the folder of this version if it exists.

The workflow imports the files, builds the packages to check them, and opens a pull request with the URLs and the
file versions. Review it, merge it, and publish with the Release workflow (read [Publishing](Publishing.md)). If the
files are identical to the files in `Source/Content/`, the run opens no pull request and says so in its summary.

### Add a new release (ex. 2028)

1. Add the year and its .NET framework to `releases` in `Packages.json` (ex. `"2028": "net10.0"`). Use the
	framework that Autodesk names for add-ins of that release. Merge this change first: the import stops for a year
	that is not in `releases`.
2. Run the Import workflow with only **media**: the `.7z` of the direct download. The pull request adds
	`<year>.0.0`.
3. Publish it with the Release workflow. To publish before the first update, you can give a **suffix**
	(ex. `beta.1`).
4. For each update, run the Import workflow with only **update**. Each pull request replaces the older update
	folder of the release, and keeps the `<year>.0.0` folder. Publish each one.

The import supports only the releases that Autodesk supports: the current release and the three before it. When a
new release comes out, the oldest one drops out. Its folder and its packages stay as they are, and it gets no more
imports.

If the import stops for a new release, Autodesk can have changed the installer:

| Error or result | Possible cause | Change |
| --- | --- | --- |
| The update "holds Windows Installer patches" | The package is no longer `x64\InvCore\InvCore.adix` | `$adixPackage` in the script |
| "The release media does not contain …" | An API file moved to another folder | `folder` in `Packages.json` |
| A wrong package version | A new version scheme | Run with `-Version`, then fix `Get-PackageVersion` |
| "does not have a valid Autodesk signature" | A new signing certificate | Examine the certificate before you change the check |

To run the import on your computer, you also need [7-Zip](https://www.7-zip.org/). A source can be a URL or a file
that you downloaded:

```powershell
./Scripts/Import-InventorApi.ps1 -Media '<release media .7z URL or path>' -Update '<update .exe URL or path>'
```

From 2027, an update needs no release media. If you also give `-Media` or `-Base`, the import does not use it and
writes a message:

```powershell
./Scripts/Import-InventorApi.ps1 -Update '<update .exe URL or path>'
```

For 2024, give the folder of the RTM files in place of the release media:

```powershell
./Scripts/Import-InventorApi.ps1 -Base 'Source/Content/2024.0.0' -Update '<2024 update .exe URL or path>'
```

The import reads the version from the newest file version of the package DLLs (ex. `30.40.43501` is `2026.4.1`).
If it reads a wrong version, give the correct one with `-Version`. An update import removes the older update
folder of the same release, keeps the `<year>.0.0` folder, and stops if a newer update folder exists. An RTM import
removes no other folder. Each import stops if the same folder exists (use `-Force` to replace it). For the downloads and the checks,
read [Runner process](Autodesk-Installers.md#runner-process).

For a release before 2025, `-Media` also accepts a `.zip` file of the installer media, without `-Update`.

The RTM files of 2024 came from a local installation of the 2024 release. To restore them, give their folder
with only `-Base` (ex. a folder from Git history, `git show a1e02dd^:Source/Content/2024.0.0/<file>`). The import
checks the signatures and writes `2024.0.0`.

The files of 2020 to 2023 in `Source/Content/` came from installer media and local installations, before this import
existed, and stay as they are.
