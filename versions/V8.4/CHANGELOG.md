# SF25 Experience V8.4

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V8.4
- Date: 2026-12-13
- Base: V8.3
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v8_4_preview.kspkg | 619661611 | FA434D5D7F20AF35D063F9F97235581349F7C83B7AD420785A35E870A37DDB09 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Updated eight-point Transmission master-volume curve, retaining low-speed mute and progressive high-speed fade. Preserved other Transmission objects, PCM assets, strings bank, and non-target event data.

## Offline validation

- Independent decompile confirmed curve; 688 source assets and 687 decoded PCM hashes matched; 516-file round-trip clean; check-car matched V8.3.

## Runtime status and limitations

- Not installed; runtime mapping, in-game volume, and A/B listening unverified.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
