# WS-288 — Consolidate duplicated client trial receipt assertions

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Review
**Owner** Core Client
**Next** J14 reviews the five installed files after handback, then MAIN releases the four focused Windows launch-trial-rust cases.

## Finding

The normal and incompatible trial clients each carried identical assertion bodies for two receipt cases. This duplicated the expected outcomes across the two client configurations. The suite requires a distinct physical test leaf per role.

## Repair and review

C24 extracted two private test helpers into the existing gameplay-trial test module in `game/client/play/input.rs`. Each of the four existing leaves still declares its original test, under its original feature gate and selector. The owner reverse-checked all four original leaf hashes from the extracted assertions. The installed identities are in [Repair](repair.md). J14's independent review is pending.

## Verification

Static readback matched the four descriptors, role gates, includes and test names. Windows compile and execution evidence on the installed bytes is pending. The [Verification](verification.md) page lists the four exact selectors and required outcomes.

## History

- 2027-01-01 · C22 identified two byte-identical pairs against `eb71d739`. C24 integrated the helper extraction and retained both roles' registered cases. I32 recorded the installed source and released it for independent review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
