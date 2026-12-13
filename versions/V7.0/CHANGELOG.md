# SF25 Experience V7.0

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V7.0
- Date: 2026-12-11
- Base: V6.6 primary package
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v7_0_preview.kspkg | 619602315 | F3DADCEDC62B92129A85EE689287525843CA8FAA4CD62AAC17F69A7DC951D157 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Reduced two engine_int curves by 5 dB through 3,800 RPM, smooth return to V6.6 by 4,200 RPM. Transmission speed 90..390; all 161 volume curves muted at/below 90; MixerInput -1 to -0.5 dB.

## Offline validation

- INT node max error about 3.33e-9 dB; 161 curves passed low-speed mute check; 516-file round-trip clean; check-car retained baseline 32/5.

## Runtime status and limitations

- Not installed; no in-game playback, A/B listening, or actual loudness verification.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
