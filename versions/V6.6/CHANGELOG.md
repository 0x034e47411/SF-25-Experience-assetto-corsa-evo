# SF25 Experience V6.6

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V6.6
- Date: 2026-12-11
- Base: V6.5
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v6_6_preview_original_99C404D0.kspkg | 619599381 | 99C404D0259FCF790CA26D8EA502B9307B7A1D556D0B082648FEC9E5710FF352 |
| SF25_Experience_audiofix_v6_6_preview_rebuilt_alternate_9594AE71.kspkg | 619599531 | 9594AE715509A8E3A3B3B2FF5B55D19599602E126C58B103D138BFE5E2681197 |
| SF25_Experience_audiofix_v6_6_preview_rebuilt.kspkg | 619599531 | B262BA110CC8E4DE3F0CDB55E19451B69911387E75C0790ACF6EB34E066C68D8 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Transmission drivetrain_speed 60..360, initial 150; MixerInput +1 to -1 dB. Added intermediate points to two engine_int RPM curves. Removed Horn event and related assets/metadata; retained valid strings bank.

## Offline validation

- 803 metadata XML parsed with no duplicate IDs; 516-file round-trip clean; check-car remained 32/5, not a zero-error pass.

## Runtime status and limitations

- Three candidates retained: B262 primary, 9594 alternate with one-byte texture round-trip difference, and 99C original superseded due to six audio-slot lookup errors. Not installed/auditioned.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
