# WS-085 — Prove both ContactDenial baselines precede the first offer

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Awaiting prerequisite
**Owner** Client
**Next** Review the frozen setup and StartupRef, then check both original baselines against the first A offer on the released ContactDenial run.

## Finding

The separate ordinary contact encounter cannot yet prove that both original baselines precede A’s first real offer. RQ78 reproduced the missing causal edge.

## Repair and review

Client installed the supervised A-first presenter and the causal order check. The reviewed offline joins are `order.lua` 44262CCD and `contact/normalize.lua` DBB04295. The earlier startup pin 89CA9C0C is historical. Later source review identified the bounded image wait in 7CB72420. Its missing result leaves the capture requirement open. ST39 reviewed CL60's A-first route. Preserve the original slots and offers.

## Verification

The original gameplay-contact-presenter run 12D226DB passed 82/82, including wrong-body and native original and altered-take cases. Reuse that receipt only for its matching offline joins. The setup document and StartupRef need a review against the frozen build and the original role allocations before MAIN releases the row 7 ContactDenial run. That run must show both original baseline QPC upper bounds strictly before the lower bound of A's first offer in the same session, with B passive. No qualifying live result is recorded.

## History

- 2027-01-01. Mapped the remaining proof to the existing ContactDenial row 7 with independent matching for each issue. No closure is recorded.

Prior register details

Sweep 31 Dec: source done (`order.lua` 44262ccd, `contact_startup.lua` 89ca9c0c, `contact/normalize.lua` dbb04295, Client). Remaining: setup document, StartupRef review, ContactDenial live run. Earlier: B-first is incompatible with required slots. CL60 wires the supervised ordinary presenter on the existing A-first path, ST39 reviews it and RQ83 binds the resulting causal evidence under [WS-098](../WS-098/README.md). Preserve original slots and offers. Wave 3: Shared drafts the ContactDenial setup document. MAIN: One ContactDenial live run covers WS-085, [WS-098](../WS-098/README.md), WS-106 and [WS-146](../WS-146/README.md) once Rendering adds that mode to `rendering/native/src/frames/collection.rs` and the setup document is reviewed. LG1 source is finished in `frames/collection.rs`; Engine review and Testing registration are open. The setup document is a draft and unusable until the frozen build gives it source hashes. Engine accepted `frames/collection.rs` 2D03BB4A by source reading; registration still needs three `consumers.json` rows (sent to Rendering).

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
