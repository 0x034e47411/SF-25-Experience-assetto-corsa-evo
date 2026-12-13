# SF25 Experience version summary

Archive snapshot: 2026-12-13 (Asia/Taipei).

- Version directories: 32.
- .kspkg assets: 41.
- Total package size: 23,454,217,155 bytes (approximately 21.84 GiB).
- All 41 package rows are marked PASS in the reconciled inventory.

| Version | Date | Base | Packages | Release notes |
|---|---|---|---:|---|
| V1 | 2026-12-10 | Original installed Ferrari SF-25 Sound Edition | 1 | [CHANGELOG.md](versions/V1/CHANGELOG.md) |
| V2 | 2026-12-10 | V1 | 1 | [CHANGELOG.md](versions/V2/CHANGELOG.md) |
| V3 | 2026-12-10 | V2 | 1 | [CHANGELOG.md](versions/V3/CHANGELOG.md) |
| V4 | 2026-12-10 | V3 | 1 | [CHANGELOG.md](versions/V4/CHANGELOG.md) |
| V5 | 2026-12-11 | V4 | 1 | [CHANGELOG.md](versions/V5/CHANGELOG.md) |
| V6 | 2026-12-11 | V5 | 2 | [CHANGELOG.md](versions/V6/CHANGELOG.md) |
| V6.1 | 2026-12-11 | V6 | 1 | [CHANGELOG.md](versions/V6.1/CHANGELOG.md) |
| V6.2 | 2026-12-11 | V6.1 | 2 | [CHANGELOG.md](versions/V6.2/CHANGELOG.md) |
| V6.3 | 2026-12-11 | V6.2 | 1 | [CHANGELOG.md](versions/V6.3/CHANGELOG.md) |
| V6.4 | 2026-12-11 | V6.3 | 1 | [CHANGELOG.md](versions/V6.4/CHANGELOG.md) |
| V6.5 | 2026-12-11 | V6.4 | 1 | [CHANGELOG.md](versions/V6.5/CHANGELOG.md) |
| V6.6 | 2026-12-11 | V6.5 | 3 | [CHANGELOG.md](versions/V6.6/CHANGELOG.md) |
| V7.0 | 2026-12-11 | V6.6 primary package | 1 | [CHANGELOG.md](versions/V7.0/CHANGELOG.md) |
| V7.1 | 2026-12-11 | V6.6 | 1 | [CHANGELOG.md](versions/V7.1/CHANGELOG.md) |
| V7.2 | 2026-12-12 | V7.1 | 1 | [CHANGELOG.md](versions/V7.2/CHANGELOG.md) |
| V7.3 | 2026-12-12 | V7.2 only; V6.6 used for INT comparison | 1 | [CHANGELOG.md](versions/V7.3/CHANGELOG.md) |
| V7.4 | 2026-12-12 | V7.3 | 1 | [CHANGELOG.md](versions/V7.4/CHANGELOG.md) |
| V7.5 | 2026-12-12 | V7.4 | 1 | [CHANGELOG.md](versions/V7.5/CHANGELOG.md) |
| V7.6 | 2026-12-12 | V7.5 | 2 | [CHANGELOG.md](versions/V7.6/CHANGELOG.md) |
| V7.7 | 2026-12-12 | V7.6 | 1 | [CHANGELOG.md](versions/V7.7/CHANGELOG.md) |
| V7.7-special | 2026-12-12 | V7.7; INT-engine-only variant | 1 | [CHANGELOG.md](versions/V7.7-special/CHANGELOG.md) |
| V7.8 | 2026-12-12 | V7.7 | 1 | [CHANGELOG.md](versions/V7.8/CHANGELOG.md) |
| V8 | 2026-12-12 | V7.7 | 1 | [CHANGELOG.md](versions/V8/CHANGELOG.md) |
| V8.1 | 2026-12-12 | V8 | 1 | [CHANGELOG.md](versions/V8.1/CHANGELOG.md) |
| V8.2 | 2026-12-12 | V8 | 1 | [CHANGELOG.md](versions/V8.2/CHANGELOG.md) |
| V8.3 | 2026-12-13 | V8.2 | 1 | [CHANGELOG.md](versions/V8.3/CHANGELOG.md) |
| V8.4 | 2026-12-13 | V8.3 | 1 | [CHANGELOG.md](versions/V8.4/CHANGELOG.md) |
| V8.5 | 2026-12-13 | V8.4 | 1 | [CHANGELOG.md](versions/V8.5/CHANGELOG.md) |
| V8.6 | 2026-12-13 | V8.5 | 2 | [CHANGELOG.md](versions/V8.6/CHANGELOG.md) |
| V8.7 | 2026-12-13 | V8.6 Preview | 2 | [CHANGELOG.md](versions/V8.7/CHANGELOG.md) |
| V8.8 | 2026-12-13 | V8.7 Preview | 2 | [CHANGELOG.md](versions/V8.8/CHANGELOG.md) |
| V9 | 2026-12-13 | V8.8 Preview | 2 | [CHANGELOG.md](versions/V9/CHANGELOG.md) |

## Integrity notes

- Package hashes were reconciled against available version SHA256SUMS files, build manifests, and prior inventory records before this staging copy was prepared.
- The V6 early preview has a documented source hash change after its initial match; the archived copy retains the original D651... hash.
- V6.2 retains both the formal build package and the source-current rebuild because their Monza 44 texture payload differs by one byte.
- V6.6 retains the primary rebuilt package, an alternate rebuilt candidate, and the superseded original preview with separate hashes.
- Runtime and in-game listening status is version-specific; see each release note.
