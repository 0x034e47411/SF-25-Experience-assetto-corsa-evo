# SF25 Experience V8.2

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V8.2
- Date: 2026-12-12
- Base: V8
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v8_2_preview.kspkg | 619661515 | B7D91FFE5CBF089647C504B509FF43922163A5137B7B8171553466A5CB995AB2 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Changed only Transmission and Gearbox spatializer extentMode fields to AUTO; retained V8 mapping, unconditional fallback, Shuffle, four 25% entries, +3 dB parent.

## Offline validation

- INT/EXT source and compiled hashes matched V8; 516-file round-trip clean; check-car diagnostic difference 0.

## Runtime status and limitations

- Not installed; runtime spatializer behavior not validated.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
