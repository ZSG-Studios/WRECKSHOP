# Repair

[Overview](README.md)

## 2027-01-01 · Implementation

Freshness evidence must bind the actual Cargo test unit, the selected executable and dependency inputs. The superseded run reused the prior executable, and the next genuine compile exposed a separate temporary-borrow error in the fixture.

## Applied changes

Applied `game/server/authority/cases/edges/only_a_received_disconnect_retires_clean.rs` (`02B961FC` → `40C99B28`): give the Messages cursor a named mutable binding before calling `read` so the cursor outlives the iterator and assertions. The fixture assertion order and production behavior remain as before. The rebuilt units also pin `game/server/authority/peer_timing.rs`. The accepted unit input seal is `9AF6E5DB53FF446A00ED4C7636961AECEADEAC40201A726D2605A2D6C4A38FCF`. The exact before/after identity of the shared freshness script is Unknown in this issue's closure receipt.
