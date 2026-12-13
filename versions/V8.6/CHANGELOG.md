# SF25 Experience V8.6

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V8.6
- Date: 2026-12-13
- Base: V8.5
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v8_6_preview.kspkg | 619661611 | 1E737E39B7F65CB96C405CB47503D35D81CCB443ACD897D98045B19DA5CD20D2 |
| v8_6_bank_only.kspkg | 133368086 | 32A65683363F3F053C6003D01F2AD54B071B942A0852041F3C759E6F16A6556F |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Changed Gearbox EventMixerGroup from -6 to -80 dB while retaining event GUID, parameters, GroupTrack, triggers, and assets. Only Gearbox Event XML changed; 688 source assets and 687 PCM hashes matched V8.5.

## Offline validation

- Only master_bank.bank changed in 516 payload files; strings bank identical. Round-trip and independent bank decompile passed; check-car 32/5.

## Runtime status and limitations

- Not installed; in-game audibility and trigger behavior at -80 dB unverified.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
