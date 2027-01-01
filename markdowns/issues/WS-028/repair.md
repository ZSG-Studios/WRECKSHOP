# Repair

[Overview](README.md)

AS25 — The held request and terminal are checked against producer, event kind and frame at the report-referenced rows. The ordinary Movement request also must match its original row before the buffer chain. The terminal join retains tick and extent.

## Source changes and identities

Historical diagnostic-only change on source revision `514206316272f87f36adf7be711e82b1d9e206b3`. The reader was not checked into the public tree. AS24 `252FE82D` used numerical pointer order. AS25 `576C1015` validated the underlying request and readback event at the recorded position. AS26 `4C6C027B` retained that validation and was the accepted diagnostic. Product source did not change in this repair. The hashed public source below is the producer counterpart, not the diagnostic postimage.

Public source readback:

- `game/client/rendering/frame_control.rs` at `0970085932E879352ABC5F614BC82C8715563E2261FD800ECA9BF908E3B48FF3`.
