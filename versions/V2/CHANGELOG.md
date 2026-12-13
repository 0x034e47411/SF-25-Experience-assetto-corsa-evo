# SF25 Experience V2

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V2
- Date: 2026-12-10
- Base: V1
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| Ferrari_SF25_Sound_Edition_audiofix_v2.kspkg | 617392075 | 6209017332B402A916671676E28D021E86B24525A77AD17AA8932E6888CDC6F8 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Restored the known-good 4,534-byte strings bank and fixed six missing SF-25 event mappings while retaining V1 bank and mixer edits.

## Offline validation

- check-car no longer reports the six missing audio-slot mappings; remaining 32 errors / 5 warnings match baseline.

## Runtime status and limitations

- No in-game runtime test. changes.json was reconstructed from the contemporaneous README because the original standalone JSON was unavailable.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
