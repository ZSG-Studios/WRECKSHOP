# Repair

[Overview](README.md)

The Host slot fact now uses the original admission identity without comparing a per-player generation to the global admission counter. Networking accepted the wave 1 source correction. The installed [contact input reader](../../../tools/pipeline/domains/launch/contact_inputs.lua) at F72FBDEA binds the retained registration to its exact Host slot occurrence by source sequence, process association, player, peer, epoch and tick. It joins Host remote ID to the original client's local ID and checks that client's retained baseline against the slot epoch. This supplies the typed evidence route for the original A witness. It also keeps B's separate assignment and connection evidence. Equal field values from another occurrence cannot replace the retained original.

## Source changes

Applied input reader: `tools/pipeline/domains/launch/contact_inputs.lua` at F72FBDEA. The join now identifies an actual Host slot occurrence from the retained registration and then matches the original client connection and baseline. A value-equivalent row from another occurrence is insufficient. The matching upstream producer is `game/server/authority/contact_denial_slots.rs` at 31BBA6DB. The reader preimage is unknown.

## History

- Wave 1: Networking accepted the source review. The Host slot fact no longer compared its player generation with the global admission counter. The named native slot selector and genuine live witness were required.
- BATCH-R2: the slot case passed (3DF48D11). The live two-player proof remained.
- 2027-01-01: the public writer and independent reader review matched the original Host slot and client connection fields. J37's matching plan retains the same ContactDenial original as the next decisive proof.
