# SF25 Experience: Assetto Corsa EVO Ferrari SF-25 sound archive

This repository preserves archived versions, build inputs, change records, manifests, scripts, and offline verification evidence for the SF25 Experience sound package.

## Archive overview

- Version directories: 32, including V7.7-special.
- Package assets: 41 .kspkg files.
- Total package size: 23,454,217,155 bytes (approximately 21.84 GiB).
- Latest archived version: V9, dated 2026-12-13.
- Each version is intended to be published as a GitHub pre-release.

## Indexes

- [All preview releases](docs/RELEASE_INDEX.md)
- [Version summary](docs/VERSION_LOG.md)
- [Package inventory and SHA-256 values](docs/PACKAGE_INVENTORY.csv)
- [Archive policy](docs/ARCHIVE_POLICY.md)
- [V6.2 package comparison](docs/V6.2_PACKAGE_DIFF.md)

## Downloading packages

Open the [GitHub Releases page](https://github.com/zhuang0527pubg-maker/SF-25-Experience-assetto-corsa-evo/releases) and select the required version tag. Download the matching .kspkg asset. The release notes list every asset size and SHA-256 value.

Verify a downloaded file in PowerShell:

Get-FileHash -LiteralPath .\package-name.kspkg -Algorithm SHA256

Compare the result with the corresponding value in the release notes or docs/PACKAGE_INVENTORY.csv. Files with the same size are not necessarily identical; verify each candidate independently.

## Verification scope

The archive includes offline checks such as aceconv package round-trips, independent FMOD bank decompilation, metadata comparisons, PCM hashes, and check-car diagnostics. These checks do not establish in-game playback, Profiler behavior, runtime event triggering, or A/B listening. Each release note identifies completed checks and runtime items that remain pending.

## Package storage

.kspkg files are published as GitHub Release assets. They are excluded from Git blobs and Git LFS. The repository stores version files, manifests, reports, scripts, and inventory records.

## Language

The repository landing page, version index, version summary, and release notes are written in English. Technical identifiers, source filenames, JSON keys, tool output, and archived build artifacts retain their original forms.
