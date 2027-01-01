# Repair

[Overview](README.md)

2026-12-29. Workflow Tooling updated the source handoff rule to supply actual changed postimages to pending consumers. MAIN explicitly rebound PK36 before its single authorized data capture.

## Source changes

The two previously applied source changes exposed by PK36 were historical `tools/workflow/queue-handoff.ps1`, `068844EB633C9CCD897CF3D3D9636B1F41D87C44452D69FC7264429206B8B8F5` → `2AA6E6E4EB1581EB6FB52B75326945DF68802D7BFF6AC158BD47D38FFCA7AE1F`, and `tools/tests/workflow/queue-handoff.ps1`, `130023A4B44B919738F7A5E54EDC25A93ED76B2B17DE376F15D3CC4E553496DB` → `871D1D939789413A16088D2D5EDCC0FD2865F854749D800D3B9206935968B5D8`. The fix for this issue was the authoritative consumer rebind, from `9DA378BE` to `E9C1A34D` at the full identities in the overview, and the requirement to propagate changed source identities to pending consumers. The exact historical guidance delta is Unknown. The underlying workflow changes were already applied before PK36’s refusal.
