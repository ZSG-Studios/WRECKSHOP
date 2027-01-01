# WS-048 — Verify per-recipient FullDisplay masking and cues

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Server
**Next** At MAIN release, verify the credited FullDisplay and separate AddonDenial originals, including the A-only third cue.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

QA41 observed nonzero position and contact counts for B at the authored hidden steps. The expected public cue was absent after the physical begin. The later Full11 original also lacked the third Host cue at the contact-hidden checkpoint.

## Repair and review

SV53 owns the ordinary per-player presentation binding. The Server source review traced binding to admitted B in `game/server/sessions/presentation.rs` and recipient projection in `game/server/authority/presentation.rs`. A retains the ordinary values. The selected masking and cue filter apply to B. Projection can filter an existing cue, so a missing Host cue still needs a genuine producer observation. PH32 reviewed the original display and encounter criteria. QA50 owns separate addon-denial evidence.

## Verification

On the next eligible, released Windows FullDisplay run (row 5), bind the same-session passive B baseline, both role identities, the exact committed display transition, and the matching A and B snapshots at the authored checkpoints. Require the original third cue on A only at the contact-hidden step. Keep the separate row 6 AddonDenial original and its independently required outcome. A diagnostic FullDisplay original alone cannot satisfy the pair. Qualifying closed paired result and independent closure: Unknown.

## History

QA41 retained the original hidden-step and missing-cue findings. The 2026-12-29 Full11 failure remains original evidence. On 2027-01-01 the Server review confirmed the recipient binding in source and retained both live proof obligations.
