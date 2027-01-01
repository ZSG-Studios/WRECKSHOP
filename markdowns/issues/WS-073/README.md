# WS-073 — Compare the ordinary presentation result set

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Testing & Validation

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The presentation diagnostic reported a false mismatch when ordinary presentation output was checked against a selected-role contract. The selected contract described different test groups.

## Repair and review

Testing & Validation and Engine Suites matched ordinary presentation output to the two ordinary groups rather than the selected-role contract. The expected ordered set was pinned by digest 34D18B61.

[Repair](repair.md) · [Review](review.md)

## Verification

The original ordinary command exited zero and contained exactly 12 unique passing cases in the expected set. The historical false mismatch needed a corrected comparison of those originals.

[Verification](verification.md)

## History

Closed on 2026-12-29 at 02:39:53 UTC after independent review of the original command.
