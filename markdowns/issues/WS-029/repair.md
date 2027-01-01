# Repair

[Overview](README.md)

AS25 — For adjacent records in each producer stream, compare the prior endpoint with the next start. Equal boundaries are legal. A later App update may overlap the preceding Render schedule.

## Source changes and identities

Historical diagnostic-only reader change on revision `514206316272f87f36adf7be711e82b1d9e206b3`: AS24 `252FE82D` compared adjacent starts. AS25 `576C1015` checked the previous end against the next start within each stream. AS26 `4C6C027B` retained the change. The reader was not a tracked file and no product source patch was applied.

Public source readback:

- `game/client/rendering/frame_control.rs` at `0970085932E879352ABC5F614BC82C8715563E2261FD800ECA9BF908E3B48FF3`.
