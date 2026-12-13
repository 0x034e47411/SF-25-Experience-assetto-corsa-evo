# SF25 Experience V8.5

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V8.5
- Date: 2026-12-13
- Base: V8.4
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v8_5_preview.kspkg | 619661611 | 0BA2501E6D1C72BB764915E7E4DBA4CD4A17105DC12AF8FCA918851712A8A053 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Moved first two Transmission master-volume points to 0:-80 dB and 70:-20 dB; remaining points 150:0, 300:0, 330:-3, 360:-9, 390:-18, 410:-30 dB. Eight points retained.

## Offline validation

- Bank build, package unpack, bank-only pack/decompile, and 516-file round-trip completed; check-car retained 32/5.

## Runtime status and limitations

- Not installed; drivetrain_speed units, in-game audio level, and A/B listening unverified.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
