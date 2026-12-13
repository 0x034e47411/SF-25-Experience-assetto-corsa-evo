# SF25 Experience V8.7

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V8.7
- Date: 2026-12-13
- Base: V8.6 Preview
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v8_7_preview.kspkg | 619661611 | 16E469147BF6552AE929FE4CED6D3B5D34615FDEE81213403E85609BCC7DEF1A |
| v8_7_bank_only.kspkg | 133368086 | 079C259C798B51F4F105DC1057BECF11A0B94CD69DAC65827900D81CD8684F8C |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Changed second Transmission master-volume point from 70:-20 to 110:-80 dB; retained eight-point curve and high-speed fade. Gearbox EventMixerGroup remains -80 dB.

## Offline validation

- 516-file round-trip had no SHA mismatches; independent bank pack/decompile confirmed curve, Gearbox level, PCM, and metadata.

## Runtime status and limitations

- Not installed; parameter units, in-game audio, and A/B listening unverified.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
