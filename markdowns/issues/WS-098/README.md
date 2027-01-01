# WS-098 — Preserve the original ContactDenial presenter fields

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Awaiting prerequisite
**Owner** Rendering & UI
**Next** Review the frozen setup and StartupRef, then verify typed presenter results and run Contact-after-Movement analysis on the released original row 7 capture.

## Finding

PF55 found the proposed presenter intake loses the actual installed-view value, conflates eligibility with confirmation and accepts a nonpositive raw counter.

## Repair and review

PF56 independently checked the corrected installed-view, eligibility versus confirmation, and positive raw QPC fields and their refusals on RQ83. The installed frame collection D43CC7D7 includes the ContactDenial scope and refuses mixed or unknown scopes. The three previously requested build-consumer rows D472–D474 are installed and the positive native selector is registered. The earlier 2D03BB4A Engine acceptance was a source review on its own pin.

## Verification

The G2C Windows native-frame batch passed 4/4 on the matching collector and descriptor. The reviewed setup and original ContactDenial run are still prerequisites. Those originals must supply the actual role, installed view, distinct eligibility and confirmation, positive raw QPC, denial/restoration and Movement-to-Contact readbacks.

## History

- 2027-01-01. G2C receipt reconciliation matched original passing leaves to the installed source. Historical results and outstanding original role evidence remain in [Verification](verification.md).

- 2027-01-01. Mapped the remaining proof to the existing ContactDenial row 7 with independent matching for each issue. No closure is recorded.

Prior register details

Current F: Last1 819EBA78 verified the offline collector and its registered native case. D416 binds the declaring collection module; no duplicate inventory row is needed for its included case. Supervised ContactDenial and dedicated rendering-frames/contact-after-movement remain due on matching reviewed inputs, with original role, view, eligibility/confirmation, positive QPC and denied/restored evidence. History: Sweep 31 Dec: source done (`frames/collection.rs` d43cc7d7, Rendering & UI). Open: a review naming that hash, and whether `contact_denial_collection_is_read.rs` needs its own `consumers.json` row (Testing). Earlier: PF56 independently verified all three corrected fields and failure controls on RQ83 source. Integrate with the supervised presenter adapter and verify genuine original role and timing evidence when authorized. D104-CONTACTR `2C1D443A` passed all 80 presenter cases, including physical, eligibility, confirmation, zero/negative QPC and wrong-body refusals. Original role and timing evidence remain due. MAIN: One ContactDenial live run covers [WS-085](../WS-085/README.md), WS-098, WS-106 and [WS-146](../WS-146/README.md) once Rendering adds that mode to `rendering/native/src/frames/collection.rs` and the setup document is reviewed. LG1 source is finished in `frames/collection.rs`; Engine review and Testing registration are open. The setup document is a draft and unusable until the frozen build gives it source hashes. Engine accepted `frames/collection.rs` 2D03BB4A by source reading; registration still needs three `consumers.json` rows (sent to Rendering).

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
