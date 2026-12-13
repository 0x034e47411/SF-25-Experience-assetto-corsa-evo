# SF25 Experience archive policy

This document defines the long-term archive rules for the SF25 Experience project. Starting with V6.6, every new version must be archived when its build work is completed.

Archive root: D:\SF-25 Experience\

## Directory structure

- versions/Vx/: one directory per version, containing the package, changes.json, and README.md.
- versions/Vx/build_manifest.json: preserve the build manifest when available. Keep original JSON, source records, and build logs when they help establish version provenance.
- docs/VERSION_LOG.md: record the date, base version, changes, package size and SHA-256, installation state, test results, and known limitations.
- docs/PACKAGE_INVENTORY.csv: one row per archived package, including version, archive-relative path, bytes, SHA-256, source-relative path, source SHA-256, verification result, and notes.

## Required process for every version

1. Confirm that the final package, changes JSON, README, and available build manifest exist. Record their source paths.
2. Create a new versions/Vx/ directory. Preserve the package by copying its original bytes. Do not rebuild, recompress, or modify the package after archiving.
3. Calculate source and archive SHA-256 values and file sizes independently. They must match exactly. Mark an inventory row PASS only after the comparison succeeds.
4. Confirm that source and archive LastWriteTimeUtc values match. Do not manually change or forge timestamps. If the copy method does not preserve timestamps, use a method that does and repeat the check.
5. Update docs/VERSION_LOG.md with the actual build version, base version, changes, SHA-256, installation result, in-game test result, and incomplete items.
6. Update docs/PACKAGE_INVENTORY.csv with every package for the version. List preview, rollback, source-current, and other distinct variants separately, with their source paths, hashes, and differences.
7. Re-read the inventory and recalculate each archived package SHA-256. Confirm that the inventory, actual files, and version records agree. Mark the archive complete only after all checks pass.

## Retention and discrepancy handling

- Never overwrite an existing version directory or package. Keep candidates with different SHA-256 values under separate file names.
- If source and archive hashes, sizes, or timestamps differ, or if the build-record hash does not match the actual package, mark the item pending investigation and retain every source. Never report a mismatch as PASS.
- Establish package identity by cross-checking the package SHA-256 in the build manifest or changes JSON, build output, and rollback backups. Matching filenames or sizes alone are insufficient.
- Normal file-system write times caused by editing documentation are expected. The prohibition on timestamp changes concerns deliberately rewriting source or archive package timestamps.
- Do not delete working directories, rollback backups, or candidate packages as part of archiving. The archive is append-only.

## Completion report

For each version, report the archive location, package size, source and archive SHA-256 values, timestamp comparison, inventory updates, and unfinished validation. Do not claim archiving is complete if any required check failed.
