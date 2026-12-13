# SF25 Experience V7.3

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V7.3
- Date: 2026-12-12
- Base: V7.2 only; V6.6 used for INT comparison
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v7_3_preview.kspkg | 619661291 | E0D13AF92D2BB70DC5C0F392A6AC6D1DA1E977B345BBDE550C211B4AA64589BC |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- INT master offset -5 dB through 4,200 RPM, S-curve to 0 dB at 5,500 RPM. Transmission MixerInput 0 dB; Gearbox parents +3 dB; EXT/Turbo/Backfire assets retained.

## Offline validation

- Source metadata INT gate passed; compiled bank had two low-RPM exceptions at 200/300 RPM due to ACEconv -80 dB clamp. Compiled comparison 300-15,000 RPM passed; 516-file round-trip clean.

## Runtime status and limitations

- Not installed. Source-metadata PASS is not a full-range compiled-bank PASS.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
