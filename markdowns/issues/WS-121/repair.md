# Repair

[Overview](README.md)

The original Host check compared a per-player generation with a global admission count. These identify different events, so B could lose its slot fact and a renewed worker could lose A's. The installed [slot producer](../../../game/server/authority/contact_denial_slots.rs) at 31BBA6DB uses the original admission identity. The ordinary asynchronous authority writer flushes each slot observation after serializing it. Networking accepted the wave 1 source correction. The independent publication readback confirmed the linked mapping from the original Host identity to the emitted peer, remote ID, player, epoch, slot and tick. The after-close fixture can verify written values, but closing the stream can mask an omitted immediate flush.

## Source changes

Applied slot producer: `game/server/authority/contact_denial_slots.rs` at 31BBA6DB. The checked original change replaced a comparison across unrelated generation and admission counters with the original admission identity. The asynchronous writer now flushes the slot before another event or close. The historical writer's separate preimage and postimage are unknown. The native selector validates the producer; the flush and launcher order remain live obligations.

## History

- Wave 1: Networking accepted the source review. RQ87 independently verified isolated publication on SV70 in 104.116 seconds. Actual integration, original writer and launcher transfer were pending at that point.
- BATCH-R2: the slot case passed (3DF48D11). The live two-player proof remained open.
- 2027-01-01: independent Windows selector readback confirmed reusable offline authority coverage, and the public writer/reader review kept immediate live delivery as a separate obligation. J37's current matching plan retains the same row 7 original.
