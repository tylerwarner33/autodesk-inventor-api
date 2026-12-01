# Development

How to build the packages and add an Inventor release or update. To publish them, read
[Publishing](Publishing.md).

## Requirements

- Windows.
- [PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows).
- The .NET 10 SDK.

## Repository layout

| Path | Contents |
| --- | --- |
| `Packages.json` | The packages, their dependencies, and the framework of each release. Their order is the build order. |
| `Tools/` | The import and build scripts |
| `Source/` | The pack project |
| `Source/Content/` | The Autodesk files, one folder for each version |
| `.nuget/` | The icon of the packages |
| `.github/workflows/` | The manual publish workflow |
| `artifacts/` | The built packages. Not in Git. |

## Build the packages

Build the packages from `Source/Content/<version>/` into `artifacts/packages/`:

```powershell
./Tools/Build-Packages.ps1
```

To build one version as a prerelease:

```powershell
./Tools/Build-Packages.ps1 -Version 2027.2.0 -Suffix beta.1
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

1. For a new release, add the year and its framework to `releases` in `Packages.json`.
2. Import the files into `Source/Content/<version>/`. The script accepts an Inventor installation folder or an
	installer media `.zip` file. It installs nothing, and it accepts only files with a valid Autodesk signature.

	```powershell
	./Tools/Import-InventorApi.ps1 -Source "$env:ProgramFiles\Autodesk\Inventor 2027"
	```

	```powershell
	./Tools/Import-InventorApi.ps1 -Source "$env:USERPROFILE\Downloads\Inventor_2021.zip"
	```

3. Build the packages.

The version comes from the file version of `Autodesk.iLogic.Interfaces.dll` (ex. `29.40.40700` is `2025.4.0`). If
the script reads a wrong version, give the correct one with `-Version`. An update gets its own version folder. A
`.msp` update patch is not a source: install the update, then import from the installation folder.

The files of 2020 to 2024 come from installer media. The files of 2025 and later come from an installation.
