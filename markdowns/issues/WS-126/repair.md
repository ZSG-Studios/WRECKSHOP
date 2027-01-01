# Repair

[Overview](README.md)

TI86 (3984BCF7) corrected the portable count from 56 to 58. The Windows count remained 68 and the selected group counts remained 25/46/25. Engine Suites independently checked both receipt paths and the missing, duplicate and wrong-role refusals (ES63, control evidence 0DCED4C8).

## Source changes

TI86's checked historical patch 3984BCF7 made the following inventory changes. The before/after pairs are for the reviewed candidate. Applied verification comes separately from D104-115R selection 3 and the current registered inventory names the portable pair in `tools/tests/expected.json`.

- `tools/tests/expected.psd1` — 8F143E23 → 075C482D, adds the shared pair to the portable expected inventory.
- `tools/tests/layout.ps1` — 17F7CEB2 → 2213D8F7, keeps the layout check aligned with the canonical pair.
- `tools/wreckshop.ps1` — 4A2C3D5E → 5B67484E, includes the pair in the historical ordinary full-workspace comparison regardless of the Windows-only condition.

The Windows observer and decoder eligibility and selected groups were held unchanged.

## History

- 2026-12-29 06:26:34.812 UTC — ES63 independently reviewed the corrected inventory and refusal controls.
- 2026-12-30 15:53:15.175 UTC — D104-115R exited 0. Closure was recorded at 15:55:32.913 UTC.
