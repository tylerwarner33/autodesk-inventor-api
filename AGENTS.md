# Autodesk Inventor API packages

Builds unofficial NuGet reference packages from the Autodesk Inventor and iLogic assemblies in `Source/Content/`.
See `README.md` for the packages and the version rule, `Docs/Development.md` for the build and import commands,
`Docs/Autodesk-Installers.md` for the Autodesk download links and installer formats, and `Docs/Publishing.md` for
the Release workflow.

## Rules

- **`Source/Content/` holds Autodesk files**, which the owner keeps in this public repository. Add them only with
	`Scripts/Import-InventorApi.ps1` (or the `Import` workflow, which runs it), which checks the Autodesk signature. Do
	not edit them, and do not change their line endings. Add no other Autodesk files, ex. release (RTM) base files or
	`.msp` patches.
- **One folder for each release in `Source/Content/`:** the newest update. The import removes the older folder.
- **Download Autodesk files only from an `autodesk.com` host.** Do not use a link from another site, even when it
	names an Autodesk file.
- **Do not publish a package** to nuget.org or another shared feed unless the owner tells you to. This includes a
	start of the `Release` workflow. A published version cannot be replaced.
- **Keep the name `.github/workflows/Release.yml`.** The Trusted Publishing policy on NuGet.org names the file. Do
	not add a push or tag trigger.
- **The `Import` workflow publishes nothing.** It opens a pull request. Do not make it publish or merge.
- **The `TrackUpdates` workflow only opens issues.** It reads the release notes and downloads no Autodesk installer.
	Do not make it start an import or a release.
- **Do not mark a package or an Autodesk file as MIT.** The packages use `README.md` as their license file. Its
	`License` section limits the MIT license to this repository and excludes the Autodesk files.
- **Keep `ref/<framework>/` in each package.** Do not add a `lib/` folder. Consumers must not copy the assemblies.
- **The folder `Content` matches the `<Content>` item** in the pack project. Keep the two names the same.
- **The order in `Packages.json` is the build order.** Put a package after the packages that it depends on.
- **`README.md` is also the page of each package on NuGet.org.** Keep it only for consumers, and put build and
	publish information in `Docs/`. Use full URLs for links to files, because a relative link does not work there.
- **Keep `artifacts/` out of Git.** It holds build output.
- **One version for each release.** All packages of a release have the same version, and depend on each other with
	that exact version.
- **No private data.** Do not write user names, machine names, or absolute user paths. Write a variable
	(ex. `%USERPROFILE%`).

## Check a change

There are no automated tests. After a change to `Packages.json` or a script, run `Scripts/Build-Packages.ps1`. Then
build a small project for each framework against `artifacts/packages/`, with an isolated package folder
(`dotnet build --packages <temporary folder>`), so the global cache keeps no test copy.
