# Repair

[Overview](README.md)

**2027-01-01** Record native old-link closure separately from the logical Host retirement. Keep exact old and replacement peer and epoch plus stable player, and bind the close after new admission and before the relevant final publication.

## Patch and source record

**Installed source references.** `game/server/authority/edges.rs` (`2AE6C87E`) ties the old transport action to successful replacement; `game/server/live/observations.rs` records observed `replacementTransportClosed` for the exact old/new tuple. `tools/pipeline/domains/gameplay/session/review_motion.lua` moved from `8A62DEF8` to the installed `9A8D4D8E` after-file with passive original A continuity. `tools/pipeline/domains/launch/role_order.lua` (`38FA0F0A`) carries the current original-A boundaries. The single preimage for the grouped Server authority changes is Unknown. These source references do not certify a live close.

The 2026-12-31 user decision is to disconnect the old connection immediately after successful same-player admission, preserve it on failed admission and keep distinct players separate. On the installed Server path, logical retirement and completed native closure are separate observations. The concurrent collector retains the old process liveness proof before cleanup as a separate fact. The user decision establishes required behavior; it does not prove the real link closed.
