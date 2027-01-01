# Repair

[Overview](README.md)

2026-12-29 record. The advisory distinguishes queue assignments from reservations and reports changed releases through the existing audit.

## Source changes

Applied as new historical files `tools/workflow/queue-handoff.ps1` at `068844EB633C9CCD897CF3D3D9636B1F41D87C44452D69FC7264429206B8B8F5` and `tools/tests/workflow/queue-handoff.ps1` at `130023A4B44B919738F7A5E54EDC25A93ED76B2B17DE376F15D3CC4E553496DB`. The advisory extracts changed release information for the existing audit. The test covers correct advice and refusal when a prerequisite is unresolved.
