# SF25 Experience V7.7-special

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V7.7-special
- Date: 2026-12-12
- Base: V7.7; INT-engine-only variant
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v7_7_special_int_preview.kspkg | 619667019 | 3BF423EAF87927E0CB91B2C6A229B1CC6B8A0768D12AA8BBB645EA407DAF7CAA |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Set engine_ext EventMixerMaster to -80 dB while preserving GUID/assets/string references. Added a 17-parameter SpatialiserEffect to engine_int main output, matching Transmission spatializer.

## Offline validation

- Bank build and independent bank-only decompile passed; 516-file round-trip clean; only master_bank.bank changed; check-car remained 32/5.

## Runtime status and limitations

- Not installed; no in-game playback.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
