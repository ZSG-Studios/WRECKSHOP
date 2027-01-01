# Repair

[Overview](README.md)

2026-12-31 — Daybreak corrected [worker completion](../../../tools/pipeline/domains/daybreak/worker_completion.lua) and its teardown path so a failed start disposes what was created without requiring a worker or each expected role to have started.

## Applied changes

Applied for the original partial-start teardown cases. Both passing selections pin the same three script paths:

| Source | SHA-256 |
| --- | --- |
| `tools/pipeline/domains/daybreak/worker_completion.lua` | `970EDBC202672BAA289C5EAF839DF72737423E051DA5D33BC471DDC4E1C748A7` |
| `tools/pipeline/domains/daybreak/connection.lua` | `5CBD59B27B2BB1647B4C4055FB54F239687FF8AB2CDF8425D9801460888539E6` |
| `tools/pipeline/domains/daybreak/launch.lua` | `BD7125E081537743A1B35F4D0C6EE28DF85D9B98FC5083AAED4E41E1287A4799` |

The exact pre-fix script digests are Unknown.
