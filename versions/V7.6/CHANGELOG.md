# SF25 Experience V7.6

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V7.6
- Date: 2026-12-12
- Base: V7.5
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v7_6_final.kspkg | 619661739 | 8BEC67239C9DF9612723E6928F05DCDE9726405A3611AACEE6C72E1AB36D5E31 |
| SF25_Experience_audiofix_v7_6_preview.kspkg | 619661739 | 8BEC67239C9DF9612723E6928F05DCDE9726405A3611AACEE6C72E1AB36D5E31 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Lowered two high-RPM engine_ext pitch curves by 7 semitones, compensated 50 cone-angle curves by +1.67 semitones; 8 points hit -24-semitone compiler floor. Added Gearbox speed conditions 0..55, proxy, and Spatialiser; Transmission MixerInput -0.3 dB.

## Offline validation

- 516-file round-trip clean; check-car 32/5 with no difference from V7.5; preview and final files identical.

## Runtime status and limitations

- Not installed; no in-game playback.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
