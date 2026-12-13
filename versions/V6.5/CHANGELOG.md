# SF25 Experience V6.5

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V6.5
- Date: 2026-12-11
- Base: V6.4
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v6_5_preview.kspkg | 619601771 | DF4A3B52398FEA1CF05664013C58508FC79F635016A0F1A017A5AF38302CBEB3 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Turbo event group -80 to -6 dB; Backfire trigger probability 60 to 100. Restored V4 Transmission mapping (maximum 300, initial 150, 311 curves / 27,625 points), retaining V6.4 gain.

## Offline validation

- 516-file round-trip, 808 XML parse, and unique-ID checks passed; check-car remained 32/5 without new diagnostics.

## Runtime status and limitations

- Build README marked not installed/not auditioned; Turbo level, Backfire frequency, speed units, and balance require runtime confirmation.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
