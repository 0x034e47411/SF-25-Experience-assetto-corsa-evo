# SF25 Experience V6

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V6
- Date: 2026-12-11
- Base: V5
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| Ferrari_SF25_Sound_Edition_audiofix_v6_final_preview.kspkg | 619601035 | BEBA94DE90CFAA111159CB01809CB2117F3E8D3783E0DAB880B79FD2E4C6CE10 |
| Ferrari_SF25_Sound_Edition_audiofix_v6_preview.kspkg | 619601035 | D6512328FBCBECCC25CF72CEEAC3A7E2FE269421614BD3CA75E16EFEEBC36B91 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Set Transmission drivetrain_speed maximum 360; remapped 311 curves from 0..350 to 65..360; 161 volume curves received -80 dB endpoints. Transmission master -2 dB; engine_ext MixerInput +1 dB.

## Offline validation

- FMOD and payload comparisons completed; archived README says only master_bank.bank differed from installed V5.

## Runtime status and limitations

- V6 recorded as installed, but trigger boundaries and loudness still needed confirmation. Two distinct V6 candidates retained.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
