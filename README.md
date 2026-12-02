# autodesk-inventor-api

Unofficial multi-version NuGet packages for the Autodesk Inventor and iLogic API reference assemblies.

> **Unofficial.** This project is not affiliated with Autodesk. The assemblies and their XML documentation are
> Autodesk files, the MIT license does not apply to them, and this project grants no rights to them. Read
> [NOTICE.md](https://github.com/tylerwarner33/autodesk-inventor-api/blob/main/NOTICE.md).

## Packages

Each package ID starts with `TylerWarner.Inventor.Api.`, and each package brings its dependencies.

| Package | Assembly | Depends on |
| --- | --- | --- |
| `Interop` | `Autodesk.Inventor.Interop` | - |
| `iLogic.Types` | `Autodesk.iLogic.Types` | `Interop` |
| `iLogic.Interfaces` | `Autodesk.iLogic.Interfaces` | `Interop`, `iLogic.Types` |
| `iLogic.Runtime` | `Autodesk.iLogic.Runtime` | `Interop`, `iLogic.Interfaces`, `iLogic.Types` |
| `iLogic.Automation` | `Autodesk.iLogic.Automation` (no XML documentation) | `Interop`, `iLogic.Interfaces` |

The assemblies are for compile time only. Nothing is copied to your output folder, because Inventor supplies them
at run time.

## Usage

```xml
<ItemGroup>
	<PackageReference Include="TylerWarner.Inventor.Api.Interop" Version="2027.*" />
</ItemGroup>
```

For a project that builds for more than one release, use a property (ex. `Version="$(InventorVersion).*"`). With
central package management, a floating version also needs `CentralPackageFloatingVersionsEnabled`.

## Versions

The version is `<product year>.<update>.<patch>`. All packages of a release have the same version and depend on
each other with that exact version.

| Inventor | Version | Framework |
| --- | --- | --- |
| 2020 | `2020.0.0` | `net47` |
| 2021 | `2021.0.0` | `net48` |
| 2022 | `2022.0.0` | `net48` |
| 2023 | `2023.0.0` | `net48` |
| 2024 | `2024.5.0` | `net48` |
| 2025 | `2025.5.0` | `net8.0` |
| 2026 | `2026.4.1` | `net8.0` |
| 2027 | `2027.2.0` | `net10.0` |

Each supported release (the current release and the three before it) follows the newest Autodesk update. A weekly
check of the Inventor release notes finds new updates and releases, and each new version is published after a
review. The 2020 to 2023 packages get no more updates.

The framework is the one that Inventor hosts. A prerelease (ex. `2027.2.0-beta.1`) is not selected by a floating
version, so give its full version.

## Contributing

To build or publish the packages, read
[Development](https://github.com/tylerwarner33/autodesk-inventor-api/blob/main/Docs/Development.md) and
[Publishing](https://github.com/tylerwarner33/autodesk-inventor-api/blob/main/Docs/Publishing.md).

## License

[MIT](https://github.com/tylerwarner33/autodesk-inventor-api/blob/main/LICENSE) for the source code, scripts, and
documentation of this repository only. It does not apply to Autodesk files. Read
[NOTICE.md](https://github.com/tylerwarner33/autodesk-inventor-api/blob/main/NOTICE.md).
