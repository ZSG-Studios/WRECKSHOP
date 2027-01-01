# WS-294 — Share gameplay fixture assertions across role tests

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Review

**Owner** Core · Engine

**Next** J03 reviews the seven changed test files. After MAIN releases the reviewed inputs, run the six existing Windows x64 offline launch-trial-rust selectors listed in Verification.

## Finding

Seven groups of gameplay fixture tests repeated identical assertions across the client, server and incompatible-client roles. The longer repeated bodies could drift if a later correction updated only one role. No runtime defect was observed during this source audit.

## Repair and review

Core · Engine moved two multi-assertion bodies into the existing test-only parent and retained each of the six role-specific files and its original test function. The remaining five triplets keep their short, self-contained assertions. The installed source delta is based on `eb71d739`. J03 independent review is pending.

## Verification

Static readback matched the six original descriptor paths, role gates and Rust test filters. The changed bytes have no compile or execution result. The focused proof is six original cases in `launch-trial-rust` on Windows x64 offline, one for each affected role and behavior, with exact source bindings and an ordinary passing terminal.

## History

- 2027-01-01 · C27 installed the test-only consolidation on `eb71d739`; I32 recorded its source identities and assigned review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
