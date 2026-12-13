# SF25 Experience V6.2

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V6.2
- Date: 2026-12-11
- Base: V6.1
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| Ferrari_SF25_Sound_Edition_audiofix_v6_2_preview.kspkg | 619601035 | 984966D3B6070EA3D41EEA778F9F3FE38C021CFC41FC016A0B1201B787664C25 |
| Ferrari_SF25_Sound_Edition_audiofix_v6_2_preview_source-current_52C83BD6.kspkg | 619601035 | 52C83BD6AFACF2BC18DEE2B35BBCC4C33E4412F3149D0B2CD33AB5BC8B62FD02 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Formal changes record raises Transmission MixerInput from -6.0012321 to -2.0012321 dB. Original changes JSON event path says gearbox while its text says Transmission. Both formal and source-current package candidates retained.

## Offline validation

- Formal hash matches changes.json and rollback backup; source-current package matches 514-file payload. Candidates differ by one byte in Monza 44 ext_skin_c.texturemips at offset 3,262,610; other 513 files match.

## Runtime status and limitations

- Reason and visual impact of the texture byte difference are unknown; no confirmed in-game A/B result.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
