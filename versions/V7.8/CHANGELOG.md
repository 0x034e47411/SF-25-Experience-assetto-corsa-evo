# SF25 Experience V7.8

> GitHub preview release. This document records the archived build and available offline verification evidence.

- Release tag: V7.8
- Date: 2026-12-12
- Base: V7.7
- Release type: Pre-release

## Package assets and SHA-256

| File | Size (bytes) | SHA-256 |
|---|---:|---|
| SF25_Experience_audiofix_v7_8_preview.kspkg | 619661739 | 5A61DE0DF516EC4BEEDA59715EDBC6EBFB32E13E3998D0777F9307C2E9EB2941 |

The filenames, sizes, and hashes are taken from the reconciled archive inventory. Each listed .kspkg is an independent release asset.

## Changes

- Restored 311 Transmission curves to V6.6 shape with X shifted +50; 112,861 sampled comparisons had zero error. Speed preset 0..400, initial 150; low-speed mute below 50, fade -80 dB at 50 to 0 dB at 65; Backfire conditions shifted +50.

## Offline validation

- Static gates passed for Transmission, low-speed mute, Gearbox, retained INT/EXT hashes; audio assets match V6.6.

## Runtime status and limitations

- Backfire upper condition 25,050 exceeds rpms preset maximum 25,000. Runtime and listening not tested.

The archived package assets are preserved as-is; generating these English release notes does not repackage them.
