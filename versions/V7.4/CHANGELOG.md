# SF25 Experience V7.4

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V7.4
- Date: 2026-12-12
- Base: V7.3
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v7_4_preview.kspkg | 619661419 | C07A613BDFBECE5C5DDB739F99F5634F1FC3A434D6FEFA8781534195D6F329B6 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Corrected compiled INT low-RPM taper for ACEconv -80 dB clamp; raised EXT EventMixerMaster from -2 to +3 dB. Retained all 53 decoded EXT/Turbo/Backfire PCM files and strings bank.

## Offline validation

- Independent bank decompile passed 151 INT checkpoints from 0-15,000 RPM, max step 0.5 dB; 516-file round-trip passed; check-car 32/5 no diff.

## Runtime status and limitations

- Not installed; no in-game execution or listening.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
