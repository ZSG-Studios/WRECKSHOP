# WS-137 — Discovery controls track the registered Host cases

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

TI97 discovery passed only 78/88. The synthetic Cargo listing used the 56 base Host names and omitted 12 registered shared and Windows names. After that correction, TI98 reached 87/88 because the ABI-package omission control still expected the old list.

## Repair and review

TB81 corrected the synthetic Host inventory at 780023EA. TI99 updated only the independent negative expectation to the current suite names at D04B51B9. Production registration and the ABI refusal predicate were preserved. QA74 independently compared both transitions, the current registry and the receipt.

## Verification

The focused follow-up passed 4/4 and the official TI99 receipt 224A3ADD passed all 88 registered discovery labels with native exit zero. QA74 matched all 88 labels, including the ten TI97 failures and the TI98 ABI-package omission case. The intentionally invalid synthetic listing still refused all 124 unexpected names.

## History

2026-12-29. Retained TI97's first failure and TI98's separate 87/88 receipt 7695E174. TI99 completed at 10:29:17.164 UTC. Warden closed at 10:44:58 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
