# WS-109 — Deliver the native contact presenter result after teardown

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Client
**Next** After the reviewed ContactDenial setup and exact row 7 release, verify post-teardown delivery and independent normalization from both original role streams.

## Finding

The separate contact presenter result stops inside the native client after teardown, leaving no result for authorized normalization.

## Repair and review

The installed selected Join branch in `game/main.rs` 757A4073 runs the typed presenter and passes its result through the teardown finish path to a checked stdout write and flush. The formatter source is `presenter_order.rs` DE7D8CDF. Shared reviewed the Wave 1 cases, and AD27 independently verified CL61's bounded public format. Actual delivery and independent normalization still require the original selected session.

## Verification

The current Windows inline formatter cases passed in G2C A/1 (77/77), with the installed formatter and selected entry pinned. Historical native original and altered-take normalizer cases retain their original scope. Remaining proof is acknowledged post-teardown delivery and independent normalization of the original selected role streams.

## History

- 2027-01-01. G2C receipt reconciliation matched original passing leaves to the installed source. Historical results and outstanding original role evidence remain in [Verification](verification.md).

- 2027-01-01. Mapped the remaining proof to the existing ContactDenial row 7 with independent matching for each issue. No closure is recorded.

Prior register details

Testing 31 Dec, final offline review: `presenter-native-original` and `-altered-take` current. Owed: the two client-inline presenter cases (R3), live delivery. Earlier: Wave 1 added coverage (accepted by Shared source review): `gameplay-contact-presenter/presenter-native-original` and `presenter-native-altered-take`; `native-rust-client-inline/the-presenter-lines-match-the-checked-in-originals` and `an-incomplete-presentation-formats-no-line`. Earlier: AD27 independently verified the bounded CL61 public format. Startup and evidence owners retain actual acknowledged delivery and external source verification, including exact types and unavailable outcomes. Audit: no selector runs the live `presenter.native` path or its Rust formatter, and missing, ineligible and failed-write outcomes share one "not recorded" error. BATCH-R1 and H1c: all four cases passed (Testing credit); delivery in a live run remains.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
