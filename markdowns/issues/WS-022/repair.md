# Repair

[Overview](README.md)

**2027-01-01** The independent reviewer must compare original and replacement peers and their separate epochs under the same admitted player. Native timer evidence has to carry the Host clock instance and epoch, the original last receive and deadline, and a strict admission-before-expiry comparison.

## Patch and source record

**Installed source references.** `game/server/live/observations.rs` serializes `lastReceiveBits` with the same-clock expiry in the native retirement snapshot. `tools/pipeline/domains/gameplay/session/rejoin_collection.lua` (`9FFDCAC2`) and `tools/pipeline/domains/gameplay/session/review_motion.lua` (`9A8D4D8E`) require the bound native operands on the current route. The registered plan at `tools/pipeline/domains/gameplay/session/rejoin-plans.json` is `A64A2702`, succeeding `80CAC040` for current originals. `tools/pipeline/domains/gameplay/session/review.lua` (`E84F646D`) preserves the explicitly allowlisted legacy route and checks the current role evidence separately. A single original preimage for the grouped producer and reader deltas is Unknown.
