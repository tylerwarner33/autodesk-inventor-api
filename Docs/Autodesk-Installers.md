# Autodesk Inventor installers

Where to find the Autodesk Inventor installers and updates, what is inside them, and how a GitHub runner can get
the API files from them. This page records the research for the import. Read [Development](Development.md) for the
steps to add a release or an update.

The files in `Source/Content/` that came from local installations were only a starting point. The import gets the
files on a runner from the public Autodesk download links that this page describes.

## Summary

| Item | Result |
| --- | --- |
| Download host | Public Autodesk CDN links. They need no sign-in, no cookie, and no APS token. |
| Release (RTM) media, 2025 and 2026 | An extractor `.exe` and a `.7z` archive. The archive holds an administrative image with the files loose, including the API assemblies. |
| Update, 2025 and 2026 | An ODIS `.exe` with a `.7z` archive inside. The archive holds Windows Installer patches (`.msp`). |
| API files in an update, 2025 and 2026 | Most are binary deltas (`PA19`). They need the RTM files as a base. |
| Single-dot update (ex. 2026.1) | A delta from RTM. It is cumulative. |
| Double-dot update (ex. 2026.4.1) | A delta from the single-dot update before it. The package also holds that single-dot patch. It can change some API files (2026.4.1 changes `Autodesk.iLogic.Runtime.dll`), or none (2025.3.2). |
| 2027 and later | The release media and each update hold `.adix` packages: ZIP files with complete files, as Revit has. No MSI, no deltas. An update needs no release media. |
| Signatures | The `.exe` files have a valid Autodesk Authenticode signature. Check each API file again after you rebuild it. |

## Find a new update

Each release has a public index of its updates in the release notes, with one page for each update:

```
https://help.autodesk.com/cloudhelp/<year>/ENU/Inventor-ReleaseNotes/files/Inventor_ReleaseNotes_updates_html.html
```

The page name gives the version and the month (ex.
`updates/Inventor_ReleaseNotes_updates_2026_4_1_fixed_bugs_november_html.html` is 2026.4.1). The index of a release
that has no update yet gives 404, and so does the release notes page
(`Inventor_ReleaseNotes_release_notes_html.html`) of a release that Autodesk has not released.

The weekly Track Updates workflow reads these pages and opens an issue for each new update. Read
[Find new updates](Development.md#find-new-updates). The pages give no download link, so find the link as the next
section tells.

## Find a download link

### Autodesk Account

1. Sign in at [manage.autodesk.com](https://manage.autodesk.com).
2. For an update, go to **Products and Services**, **Product Updates**, or open the product and select the
	**Updates** tab. Set the release date filter to **All** if you do not find the update.
3. For the release media, open the product, select the arrow next to **Install**, and select **Direct download**.
4. To get the URL and not the file, use **Copy Download Link**.

Autodesk documentation:

- [How to get a direct download link rather than web install file](https://www.autodesk.com/support/technical/article/caas/sfdcarticles/sfdcarticles/How-to-get-a-direct-download-link-rather-than-web-install-file-for-Autodesk-software.html)
- [How to download product updates from Autodesk Account](https://www.autodesk.com/support/technical/article/caas/sfdcarticles/sfdcarticles/How-to-Access-Product-Updates-in-Autodesk-Accounts.html)
- [Understanding the download methods in Autodesk Account](https://www.autodesk.com/support/technical/article/caas/sfdcarticles/sfdcarticles/Understanding-the-download-methods-in-Autodesk-Account.html)
- [How to download Autodesk software](https://www.autodesk.com/support/download-install/individuals/download/download-methods)
- [Software installation guide](https://www.autodesk.com/support/download-install/individuals/configure/install-your-product)
- [Update Autodesk software](https://www.autodesk.com/support/download-install/individuals/manage/update-your-software)

You must sign in to find a link. A runner does not sign in to download the file.

### Autodesk Community

The Installation & Licensing forum has a thread of direct links for each product year. The links in them point to
Autodesk hosts. Check each link against Autodesk Account before you use it.

| Year | Thread | Inventor Professional links in it (searched on 2026-12-01, all pages) |
| --- | --- | --- |
| 2022 | [2022 Products Direct Download links](https://forums.autodesk.com/t5/installation-licensing-forum/2022-products-direct-download-links/m-p/10178655) | 3 parts, `Inventor_Pro_2022_English_Win_64bit_Dlm_00N_003.sfx.exe`, on `http://trial2.autodesk.com` |
| 2023 | [2023 Product Download links](https://forums.autodesk.com/t5/installation-licensing-forum/2023-product-download-links/m-p/11067891) | 3 parts, `Inventor_Pro_2023_English_Win_64bit_Dlm_00N_003.sfx.exe`, on `http://dds.autodesk.com` |
| 2024 | [2024 Product Download links](https://forums.autodesk.com/t5/installation-licensing-forum/2024-product-download-links/m-p/11835996) | 3 parts, `.sfx.exe`, on `efulfillment.autodesk.com`, with an `authparam` that can expire |
| 2025 | [2025 Product Download links](https://forums.autodesk.com/t5/installation-licensing-forum/2025-product-download-links/m-p/12663593) | The release media (`.exe` and `.7z`) |
| 2026 | [2026 Product Download links](https://forums.autodesk.com/t5/installation-licensing-forum/2026-product-download-links/m-p/13389658) | The release media (`.exe` and `.7z`) |
| 2027 | [2027 Product Download links](https://forums.autodesk.com/t5/installation-licensing-forum/2027-product-download-links/m-p/14055738) | The release media (`.exe` and `.7z`) |

The threads have the release media only. None of them has an update link (`_Update.exe`), so get the update links
from Autodesk Account. The media of 2024 and earlier is a self-extracting `.sfx.exe` in 3 parts, which the import
cannot read. Read [Release media of 2024](#release-media-of-2024).

### Do not use other hosts

Third-party sites copy these links and also host modified installers. Use only a URL on an Autodesk host, and check
the Autodesk signature of each file.

## URL patterns

| Download | Pattern |
| --- | --- |
| Release media, 2025 and later | `https://efulfillment.autodesk.com/NetSWDLD/ODIS/prd/<year>/INVPROSA/<GUID>/SFX/Inventor_Professional_<year>_English_Win_64bit_db_<part>_<parts>.<exe or 7z>` |
| Update, 2025 and later | `https://up1.autodesk.com/prd/<year>/INVPROSA/<GUID>/Inventor_<version>_Update.exe` |
| Update, 2024 | `https://up1.autodesk.com/<year>/INVPROSA/<GUID>/Inventor_<version>_Update.exe` (no `prd/`) |

- `INVPROSA` is the product code of Inventor Professional. The ODIS manifest calls it `PLC`.
- The GUID of an update URL is the `upi2Hash` attribute in the `setup.xml` of that update. You cannot calculate it
	from the version, so you must find each link.

### Examples

These links worked without a sign-in on 2026-12-01.

| File | Size (bytes) | Last modified | Source of the link |
| --- | --- | --- | --- |
| [Inventor_Professional_2026_English_Win_64bit_db_001_002.exe](https://efulfillment.autodesk.com/NetSWDLD/ODIS/prd/2026/INVPROSA/4262E5C6-0D93-3251-AD48-1E947463A640/SFX/Inventor_Professional_2026_English_Win_64bit_db_001_002.exe) | 16,366,984 | 2025-02-21 | Autodesk Community |
| [Inventor_Professional_2026_English_Win_64bit_db_002_002.7z](https://efulfillment.autodesk.com/NetSWDLD/ODIS/prd/2026/INVPROSA/4262E5C6-0D93-3251-AD48-1E947463A640/SFX/Inventor_Professional_2026_English_Win_64bit_db_002_002.7z) | 5,656,993,836 | 2025-02-21 | Autodesk Community |
| [Inventor_Professional_2025_English_Win_64bit_db_002_002.7z](https://efulfillment.autodesk.com/NetSWDLD/ODIS/prd/2025/INVPROSA/E578CB4E-CF55-3E4D-9A8A-213245140B78/SFX/Inventor_Professional_2025_English_Win_64bit_db_002_002.7z) | 5,666,639,373 | 2024-02-22 | Autodesk Community |
| [Inventor_Professional_2027_English_Win_64bit_db_002_002.7z](https://efulfillment.autodesk.com/NetSWDLD/ODIS/prd/2027/INVPROSA/447AF3F0-5A11-3D54-B8C1-9D1C88C26148/SFX/Inventor_Professional_2027_English_Win_64bit_db_002_002.7z) | 6,158,455,679 | 2026-02-17 | Autodesk Community |
| [Inventor_2026.1_Update.exe](https://up1.autodesk.com/prd/2026/INVPROSA/3FCBA473-C406-323B-90D9-C5444B41F43B/Inventor_2026.1_Update.exe) | 535,269,656 | 2025-07-09 | Third-party listing |
| [Inventor_2025.3.2_Update.exe](https://up1.autodesk.com/prd/2025/INVPROSA/A03D2238-1632-3C5D-A8D8-9DDA4D4A06D9/Inventor_2025.3.2_Update.exe) | 690,251,656 | 2025-09-02 | Third-party listing |
| [Inventor_2024.5_Update.exe](https://up1.autodesk.com/prd/2024/INVPROSA/62F21E96-5F34-3363-AFBB-C8D714FF1502/Inventor_2024.5_Update.exe) | 661,597,368 | 2026-11-16 | Autodesk Account |
| [Inventor_2025.5_Update.exe](https://up1.autodesk.com/prd/2025/INVPROSA/932C2E76-C7AB-3E34-96E7-7409FF37676B/Inventor_2025.5_Update.exe) | 1,654,106,032 | 2026-09-14 | Autodesk Account |
| [Inventor_2026.4.1_Update.exe](https://up1.autodesk.com/prd/2026/INVPROSA/C0004715-00D4-3AAF-80E1-4B4CF54CB982/Inventor_2026.4.1_Update.exe) | 1,336,325,800 | 2026-11-12 | Autodesk Account |
| [Inventor_2027.2_Update.exe](https://up1.autodesk.com/prd/2027/INVPROSA/7EBFD2FC-2F3B-3BE6-904C-878C6A4F97D7/Inventor_2027.2_Update.exe) | 3,575,274,936 | 2026-11-02 | Autodesk Account |

A link that you copy from Autodesk Account has a `?session_id=…` query. Remove it: the link works without it, and
the value belongs to your download session.

Not checked: `https://up1.autodesk.com/prd/2026/INVPROSA/91EED493-476D-36BF-8069-5D1983DCA3AF/Inventor_2026.0.1_Update.exe`
and `https://up1.autodesk.com/2024/INVPROSA/8F4946FF-8F12-3982-AF77-0854E2AC7D94/Inventor_2024.2_Update.exe`.

## Release media (RTM)

For 2025 and later, the release media is two files: a small extractor `.exe` and a `.7z` archive. For 2024 and
earlier, it is a set of self-extracting `.sfx.exe` files. The
[Software installation guide](https://www.autodesk.com/support/download-install/individuals/configure/install-your-product)
describes the two formats.

The 2026 `.7z` (5.66 GB packed, 9.0 GB unpacked, 5,143 files, solid LZMA2 in 6 blocks) holds the Inventor product as
an administrative image:

```
x64\INV\Inventor.msi
x64\INV\pkg.inventor.xml
x64\INV\PF\ADSK\INV\Bin\Autodesk.Inventor.Interop.dll        4,058,904 bytes
x64\INV\PF\ADSK\INV\Bin\Autodesk.Inventor.Interop.xml
x64\INV\PF\ADSK\INV\Bin\Autodesk.iLogic.Types.dll / .xml
x64\INV\PF\ADSK\INV\Bin\Autodesk.iLogic.Interfaces.dll / .xml
x64\INV\PF\ADSK\INV\Bin\Autodesk.iLogic.Runtime.dll / .xml
x64\INV\PF\ADSK\INV\Bin\Autodesk.iLogic.Automation.dll
x64\INV\PF\ADSK\INV\Bin\Public Assemblies\Autodesk.Inventor.Interop.dll / .xml
```

The files are loose, so you can extract them with 7-Zip without Windows Installer. A 7z archive keeps its file list
at the end. To list the archive without the full download, read the 32-byte start header, then the header block
that it points to, with HTTP range requests.

## Release media of 2024

The 2024 media is 3 files, `Inventor_Pro_2024_English_Win_64bit_Dlm_00N_003.sfx.exe` (2.12, 2.12, and 1.00 GB), on
`efulfillment.autodesk.com`. They download over `https` without a sign-in. Each part is a small signed Autodesk
program (the extractor that unpacks the installer when you open it) with an overlay of compressed data. Each overlay
starts with the same header: the bytes `1D 1D 1E 7C 2A 02`, then fields in hex text (the header length, the part
number of 3), the file name, and a GUID. The format has no public documentation, and 7-Zip cannot read it.

So the import does not use the 2024 media. The 2024 updates have the same `.msp` format as 2025 and 2026, and their
deltas need only the RTM API files. `-Base` gives those files from a folder (`Source/Content/2024.0.0`, which came
from a local installation of the 2024 release). Without `Inventor.msi`, the import matches each cabinet file to an
API file by the name in its key (ex. `_Autodesk.iLogic.Types.dll_86A3B197_2864_308F_9970_7312AA1B2E26`). A `PA19`
delta applies only to its exact base file, so each applied delta proves that its base file is the RTM file.

## Release media and updates from 2027 (.adix)

From 2027, Inventor uses the package format that Revit already has. The 2027 `.7z` (6.16 GB, 425 files) has no
`Inventor.msi` and no loose Inventor files. `manifest\app.inventor.xml` names the packages, and each package folder
has a `pkg.<name>.xml` and an `.adix` file:

```
x64\InvCore\InvCore.adix      836 MB  ZIP, holds the API files
x64\InvCore\pkg.invcore.xml           BuildNumber 31.0.19200.0 (2027 RTM)
x64\InvAnark\InvAnark.adix    613 MB
x64\InvPro\InvPro.adix         26 MB
```

An `.adix` is a ZIP with complete files. Its paths are URL encoded (`%20` for a space), under the install folder:

```
VFS\ProgramFilesX64\Autodesk\Inventor%202027\Bin\Autodesk.iLogic.Interfaces.dll
VFS\ProgramFilesX64\Autodesk\Inventor%202027\Bin\Public%20Assemblies\Autodesk.Inventor.Interop.dll
```

`pkg.invcore.xml` maps `[{ProgramFilesX64}]\Autodesk\Inventor 2027\` to the install folder, so the folders after it
are the folders of `Packages.json`.

The 2027.2 update `.exe` (3.58 GB, valid Autodesk signature) has the same layout, with a complete `InvCore.adix`
(BuildNumber `31.20.33400.0`). So an update import needs only the update: the release media is not necessary.

## Updates

An update `.exe` is an ODIS bundle. It has a valid Autodesk signature, and 7-Zip opens the `.7z` archive inside it.
Nothing must run.

```
Inventor_2026.1_Update.exe
└─ 7z archive (73 files)
   ├─ Setup.exe, setup.xml, x64\ASC\ASC.exe              ODIS installer
   ├─ x64\<language>\2026.1\Inventor.<lang>.2026.1.msp   language pack patches
   ├─ x64\INV\pkg.inventor.2026.1.xml                    ODIS package manifest
   └─ x64\INV\Inventor.2026.1.msp                        main patch, 207 MB
      └─ PCW_CAB_INV64                                   cabinet, 750 files
```

The file names in the cabinet are the `File` keys of `Inventor.msi`, ex.
`_Autodesk.iLogic.Interfaces.dll_56CC36A6_3064_33C4_A3FB_A913D0B8F93D`. The same file name can occur more than one
time (ex. the interop in `Bin` and in `Bin\Public Assemblies`, and earlier interop versions). Use the `File`,
`Component`, and `Directory` tables of `Inventor.msi` to find the folder of each key.

### API files in an update

| Update | Interop `.dll` / `.xml` | iLogic files |
| --- | --- | --- |
| 2026.1 | Complete files (`30.10.23300.0`, valid signature) and `PA19` deltas | `PA19` deltas |
| 2025.3 | Complete earlier interop versions (27.3 to 29.2) and `PA19` deltas | `PA19` deltas |
| 2025.3.2 | Not in the patch | Not in the patch |

`PA19` is the header of a Windows binary delta (`mspatcha`). Apply it to the exact base file to get the new file.
Windows Installer does this when it installs a patch. The Windows API `ApplyPatchToFileW` does the same.

### Patch targets

The transform summary (`INV64_TGTToINV64\[5]SummaryInformation`) names the target and the result versions. The
`MsiPatchMetadata` table holds `MinorUpdateTargetRTM`.

| Patch | Target | Result | `MinorUpdateTargetRTM` |
| --- | --- | --- | --- |
| `Inventor.2026.1.msp` | 30.0.17500 (2026 RTM) | 30.10.23300 | 1 |
| `Inventor.2025.3.msp` | 29.0.16200 (2025 RTM) | 29.30.35600 | 1 |
| `Inventor.2025.3.2.msp` | 29.30.35600 (2025.3) | 29.30.35600 | Not set |
| `Inventor.2024.5.msp` | 28.0.15300 (2024 RTM) | 28.50.50100 | Not checked |
| `Inventor.2025.5.msp` | 29.0.16200 (2025 RTM) | 29.50.49800 | Not checked |
| `Inventor.2026.4.msp` | 30.0.17500 (2026 RTM) | 30.40.43500 | Not checked |
| `Inventor.2026.4.1.msp` | 30.40.43500 (2026.4) | 30.40.43500 | Not checked |

- A single-dot update patches the RTM files. With `MinorUpdateTargetRTM`, Windows Installer removes the earlier
	patches and applies the new patch to RTM. Thus the newest update makes Inventor fully up to date.
- A double-dot update patches the single-dot update. The `2025.3.2` bundle also holds `Inventor.2025.3.msp`, so the
	installer applies RTM, then 2025.3, then 2025.3.2.
- A double-dot update does not change the product version, but it can change some API files. 2026.4.1 changes only
	`Autodesk.iLogic.Runtime.dll`, to `30.40.43501.3`. So the version rule of this repository uses the newest file
	version of the package DLLs, which gives `2026.4.1`.

References:

- [MsiPatchMetadata table](https://learn.microsoft.com/windows/win32/msi/msipatchmetadata-table) (Microsoft)
- [PatchMetadata element](https://wixtoolset.org/docs/v3/xsd/wix/patchmetadata) (WiX)
- [Patch sequencing](https://docs.revenera.com/installshield/helplibrary/AboutPatchSequencing.htm) (InstallShield)
- [Does it matter if you install all the updates, or only the newest?](https://forums.autodesk.com/t5/inventor-forum/does-it-matter-if-you-have-install-all-the-update-or-do-you-just/td-p/9829676)
	(Autodesk Community)

## Runner process

[`Scripts/Import-InventorApi.ps1`](../Scripts/Import-InventorApi.ps1) does these steps, and the
[Import workflow](../.github/workflows/Import.yml) runs it on a GitHub runner. It uses public URLs only, and installs
nothing.

From 2027, the import downloads only the update `.exe`, checks its signature, and extracts the API files from
`x64\InvCore\InvCore.adix`. With no update, it takes them from the `.adix` of the release media. Then it continues at
step 5. The steps below are for 2025 and 2026. For 2024, step 1 takes the RTM files from `-Base`, and step 4 matches
the cabinet files by name (read [Release media of 2024](#release-media-of-2024)).

1. **Get the RTM files of the year.** Download the release media `.7z`, and extract only `x64\INV\Inventor.msi` and
	the API files from `x64\INV\PF\ADSK\INV\`. The archive is solid, so 7-Zip must read the block that holds the
	files. The import downloads the archive on each run, so the repository keeps no more Autodesk files.
	`actions/cache` is not sufficient: GitHub removes a cache entry that no run reads for 7 days, and updates come
	months apart. The import follows each redirect itself and checks its host too. A connection that sends no data
	for 2 minutes stops the download.
2. **Get the patches.** Check the Autodesk signature of the update `.exe`, and extract each
	`x64\INV\Inventor.<version>.msp` from it.
3. **Check the patch targets.** `ExtractPatchXMLData` of Windows Installer gives the target product, the target
	version, the updated version, and the sequence of each patch. Each patch must be for the product of
	`Inventor.msi`, and must target the RTM version or the result of the patch before it (in the order of the
	sequence). Stop if not.
4. **Rebuild the files.** Extract the cabinet of each patch. For each API file, take the complete file if the cabinet
	has one, or apply the `PA19` delta to the current file with `ApplyPatchToFileW`. A file that the cabinet does not
	hold did not change. Each API file in the media must have a `File` key. Stop if not.
5. **Check the result.** Each `.dll` must have a valid Autodesk signature. A patch that changes the minor version
	(an update, not a double-dot update) must change `Autodesk.iLogic.Interfaces.dll` to its updated version. Each
	`.dll` that had the iLogic version in the RTM media must have at least the iLogic version at the end. A hotfix can
	make a file newer (2026.4.1), but a file that stays older did not get its update. From 2026, this includes the
	interop. The interop of 2025 and earlier has its own version (ex. `29.3.0.0` in 2025.4), so only its major version
	is checked.
6. **Write `Source/Content/<version>/`** and remove the older folder of that year. If the folder of that version
	exists, stop, unless the `force` input (`-Force`) is on. The workflow then builds the
	packages and opens a pull request with the URLs, as Nice3point does. Publish only after the merge, with the
	Release workflow.

As an alternative to step 4, `msiexec /a Inventor.msi /p <patch>.msp` patches the complete administrative image.
This needs all 9 GB of the image on the runner.

### Map the cabinet keys to folders

The cabinet names each file by its `File` key, not by its path. Three tables of the RTM `Inventor.msi` give the
path:

```
File       _Autodesk.Inventor.Interop.dll_13E4C1DE_…  ->  Component_ , FileName "…|Autodesk.Inventor.Interop.dll"
Component  <Component_>                              ->  Directory_
Directory  <Directory_>                              ->  Directory_Parent, DefaultDir "…|Public Assemblies"
           (follow Directory_Parent to the root)     ->  PF\ADSK\INV\Bin\Public Assemblies
```

The map is necessary because the same file name occurs in more than one folder (ex. the interop in `Bin` and in
`Bin\Public Assemblies`), and each copy has its own delta. Apply each delta to the RTM file in the same folder.

### Test result

Tested on 2026-12-01 on a local Windows computer, with the 2026 RTM media and the 2026.1 update:

| Step | Result |
| --- | --- |
| Download the RTM `.7z` (5.66 GB) | 302 seconds |
| Extract only `Inventor.msi` and the API files of `Bin\` | 5 seconds |
| Map the cabinet keys with the `File`, `Component`, and `Directory` tables | 11 files found, in `Bin` and `Bin\Public Assemblies` |
| Apply the `PA19` deltas with `ApplyPatchToFileW` (flags 0) | 9 deltas applied, 0 failed. 2 XML files are not in the patch and stay as RTM. |
| Signatures | Each rebuilt `.dll` has a valid Autodesk signature |
| Versions | Each rebuilt `.dll` is `30.10.23300.0` (2026.1) |
| Compare | The rebuilt interop `.dll` and `.xml` are byte-identical to the complete 2026.1 copies in the same patch |
| XML | Each `.xml` file is valid XML |

The import script then gave the same 9 files from the local `.7z` and the update URL in 19 seconds, with the
download of the update. It also stopped, as it must, for a newer folder of the same release, for a folder that
exists, for a URL that is not on an `autodesk.com` host, and for the 2025.3.2 update with the 2026 release media.

After a code review, a second test on 2026-12-01 gave the same files byte for byte, with no 2026 folder in
`Source/Content/` and with a relative `-WorkFolder`. The checks of the arguments (a `.zip` media with an update, a
URL that is not `https` or not on an `autodesk.com` host, an unknown media extension) stop in less than 1 second,
before a download.

The patch also adds `File` keys that the RTM `File` table does not have (ex. a second set of complete interop
files). The import does not read them. If a later patch puts an API file only under a new key, the file keeps its
RTM bytes. The version checks of step 5 then stop the import. Copies of the script that remove one key gave the
3 expected errors: a stale interop, a stale `Autodesk.iLogic.Interfaces.dll`, and a file without a key. To support
such a patch, read the `!File` table of the patch transform.

### Test of each release

Tested on 2026-12-01 on a local Windows computer, with the links of the examples table. The files in
`Source/Content/` came from local installations, so they show whether the import gives the same files.

| Sources | Result | Compared with `Source/Content/` |
| --- | --- | --- |
| `Source/Content/2024.0.0` as base + 2024.5 update | `2024.5.0`, 1 patch. 7 deltas applied, 1 complete file, 1 file unchanged. The interop is `28.3.0.0`. | Newer than `2024.0.0`, as expected. A 2023 file in the base stopped the import: no delta applied to it. |
| 2025 media + 2025.5 update | `2025.5.0`, 1 patch, 386 seconds with both downloads | Newer than `2025.4.0`, as expected. The interop stays `29.3.0.0`. |
| 2026 media + 2026.4.1 update | `2026.4.1`, 2 patches (2026.4, then 2026.4.1) | 8 of 9 files byte-identical to `2026.4.0`. Only `Autodesk.iLogic.Runtime.dll` differs, from the hotfix. |
| 2027 media only | `2027.0.0` from the `.adix` of the media | - |
| 2027.2 update only, no media | `2027.2.0` from the `.adix` of the update, 27 seconds | 9 of 9 files byte-identical to `2027.2.0` |

The first 2026.4.1 run found two errors, which are now corrected. The check required each DLL to be equal to
`Autodesk.iLogic.Interfaces.dll`, and the version came from that file only, which gave `2026.4.0`. The first 2027
run stopped because the 2027 media has no `Inventor.msi`.

Not checked yet:

- A run of the Import workflow on a hosted Windows runner (disk space and download speed). The workflow prints the
	free disk space.

## Comparison with Nice3point/revit-api

[Nice3point/revit-api](https://github.com/Nice3point/revit-api) publishes the Revit API packages. Its build uses
[ModularPipelines](https://github.com/thomhurst/ModularPipelines) for structure only. The logic for each version is
a loop with `dotnet pack` and `dotnet nuget push --skip-duplicate`.

| | Revit (Nice3point) | Inventor 2025 and 2026 | Inventor 2027 and later |
| --- | --- | --- | --- |
| Update file | `Revit_<year>_<u>_<p>.exe` on `up1.autodesk.com`, about 1.5 GB | `Inventor_<version>_Update.exe` on `up1.autodesk.com`, 0.5 to 1.7 GB | `Inventor_<version>_Update.exe` on `up1.autodesk.com`, about 3.6 GB |
| Content | 7z archive with `RCPCOM.adix`, a ZIP with complete files | 7z archive with `.msp` patches, mostly deltas | 7z archive with `InvCore.adix`, a ZIP with complete files |
| Base files needed | No | Yes, the RTM files of the year | No |
| Signature check | No | Yes | Yes |
| Folders | One for each year, the newest update | The same | The same |

Nice3point workflows:

- [`PublishUpdate.yml`](https://github.com/Nice3point/revit-api/blob/main/.github/workflows/PublishUpdate.yml) -
	manual, with the installer URL as input. It extracts the files and opens a pull request (ex.
	[Nice3point/revit-api#103](https://github.com/Nice3point/revit-api/pull/103)).
- [`TrackUpdates.yml`](https://github.com/Nice3point/revit-api/blob/main/.github/workflows/TrackUpdates.yml) -
	weekly. It reads the Revit release notes and opens an issue for a new update (ex.
	[Nice3point/revit-api#102](https://github.com/Nice3point/revit-api/issues/102)). It does not find the installer
	URL.
- [`PublishRelease.yml`](https://github.com/Nice3point/revit-api/blob/main/.github/workflows/PublishRelease.yml) -
	starts on each tag push, and packs the folder that `build/appsettings.json` pins.
- [`ExtractUpdateModule.cs`](https://github.com/Nice3point/revit-api/blob/main/build/Modules/ExtractUpdateModule.cs) -
	the download and extraction.

The workflows of this repository do the same jobs:

| Job | Nice3point | This repository |
| --- | --- | --- |
| Find a new update | `TrackUpdates.yml`, weekly, opens an issue | `TrackUpdates.yml`, weekly, opens an issue |
| Import the files | `PublishUpdate.yml`, manual, opens a pull request | `Import.yml`, manual, opens a pull request |
| Publish | `PublishRelease.yml`, on a tag push | `Release.yml`, manual only |
