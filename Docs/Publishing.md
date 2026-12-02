# Publishing

The [Release](../.github/workflows/Release.yml) workflow publishes the packages to NuGet.org. It builds the
packages, publishes them, and creates a GitHub release for each version.

## Run the workflow

It starts only by hand: select **Actions**, **Release**, and **Run workflow**. Then give one version in
`Source/Content/` (ex. `2027.2.0`), or `all`.

To test the workflow, or to publish a prerelease, also give a **suffix** (ex. `beta.1`). The packages and the
release get the version `2027.2.0-beta.1`, and GitHub marks the release as a prerelease.

## Rules

- **A published version cannot be replaced**, and this includes a prerelease. NuGet.org lets you unlist it, not
	delete it. The workflow skips a version that is already there.
- **Keep the name `Release.yml`, and add no push or tag trigger.** The workflow signs in with
	[Trusted Publishing](https://learn.microsoft.com/nuget/nuget-org/trusted-publishing), so the repository stores no
	API key. NuGet.org needs a policy for this repository and the file `Release.yml`, and the repository needs the
	`NUGET_USER` variable (**Settings**, **Secrets and variables**, **Actions**, **Variables**) with the NuGet.org
	profile name. It is a variable, not a secret, because the name is public.
