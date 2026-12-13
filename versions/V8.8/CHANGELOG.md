# SF25 Experience V8.8

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V8.8
- Date: 2026-12-13
- Base: V8.7 Preview
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v8_8_preview.kspkg | 619661611 | 04853E6EE8C3E74712A51388A603A74FA9B0EC95B658E3F7A20C16DA96D0CCA4 |
| v8_8_bank_only.kspkg | 133368086 | 6074C6BB729669A3FA0D9AEE66947E65286B9F681F13FD22FB180588437E99E5 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Changed Transmission drivetrain_speed range from 110..410 to 60..360, initial 150. Retained curve points 390/410, unreachable because FMOD clamps at 360; maximum reachable level is -9 dB at 360. Retained Gearbox at -80 dB.

## Offline validation

- Only master_bank.bank changed in 516 payload files; round-trip and independent bank decompile passed.

## Runtime status and limitations

- Not installed; game-side speed units and in-game playback unverified.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
