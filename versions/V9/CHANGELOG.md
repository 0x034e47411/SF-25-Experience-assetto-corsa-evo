# SF25 Experience V9

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V9
- Date: 2026-12-13
- Base: V8.8 Preview
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v9_preview.kspkg | 619620843 | 19CB7BA575BAA82FF4019BF22B30B1846412CF45D106287F8B24F3B950A19C39 |
| v9_bank_only.kspkg | 133327318 | 48695E0D4A383AEDB91564E69CCEBEE665CDD0A59DBA41EDDDBE6331722BC58E |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Deduplicated semantically identical AutomationCurve objects in engine_int/ext. INT curves 3,097 to 723; points 97,214 to 32,807; semantics retained for 1,590 Automators and 250 shared groups. EXT curves 278 to 104; points 11,048 to 4,630; semantics retained for 212 Automators and 100 shared groups.

## Offline validation

- Only master_bank.bank changed in 516 payload files; strings bank unchanged. Round-trip and independent bank-only pack/decompile passed; source assets and decoded PCM hashes unchanged.

## Runtime status and limitations

- Not installed; playback, event triggering, Profiler, A/B listening, and runtime handling of shared curve references remain unverified.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
