# WS-146 — Recover original client A Contact viewport and readback evidence

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Awaiting prerequisite
**Owner** Rendering & UI
**Next** After setup review and release, verify original A Movement and Contact PNGs, viewport continuity and matching PF1 evidence.

## Finding

NET90 client A lost viewport and camera observations before its Contact sample. The original viewport cause and A readback remain unavailable.

## Repair and review

UI54's observation and DB145's original-witness source are installed. The current viewport producer `observation.rs` 426E51D0 and reader `frames.rs` 3C6B790D retain actual observed loss and recovery alongside missing readback. They do not establish why NET90 lost the viewport. The ContactDenial collection D43CC7D7 and its registered consumer rows are present. A renderer recovery for the historical loss is Unknown.

## Verification

The three original client-inline script-load cases passed on the matching input.rs 61A27707 and dedicated case pins in selection 53C85068. The separate 7C2810A4 39/39 capture result pins capture.rs E1792A1D. EN72's server presentation cases cover shared wire encoding. After reviewed setup and the authorized row 7 ContactDenial run, require genuine A Movement and Contact PNGs, matching role, body, epoch and native extent, ordered ticks, cue/request correlation and original PF1 and viewport evidence. Review original pixels and use rendering-frames/contact-after-movement on the exact closed A capture. If the loss recurs retain the actual transition and missing-readback evidence. No genuine A Contact readback has been verified for this failed original.

## History

- 2027-01-01. Mapped the remaining proof to the existing ContactDenial row 7 with independent matching for each issue. No closure is recorded.

Prior register details

UI54’s diagnostic and DB145’s original-witness source are installed. EN72’s 26 server presentation cases include shared wire encoding. Verify the three client cases separately and obtain genuine A Contact output. MAIN: One ContactDenial live run covers [WS-085](../WS-085/README.md), [WS-098](../WS-098/README.md), WS-106 and WS-146 once Rendering adds that mode to `rendering/native/src/frames/collection.rs` and the setup document is reviewed. LG1 source is finished in `frames/collection.rs`; Engine review and Testing registration are open. The setup document is a draft and unusable until the frozen build gives it source hashes. Engine accepted `frames/collection.rs` 2D03BB4A by source reading; registration still needs three `consumers.json` rows (sent to Rendering).

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
