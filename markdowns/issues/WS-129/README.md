# WS-129 — Restore the presentation test build

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Server and Daybreak

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

EN59 selected 25 presentation cases and executed zero because compilation failed. The errors included a 32-bit versus 64-bit generation type mismatch and four calls to obsolete non-send World methods. Failed result 545C1113 was retained.

## Repair and review

SV72 used the current insert_non_send and remove_non_send APIs. DB124 losslessly widened the count in the then-reviewed code (24CB9ECB to FED75D00). The later generation decisions in WS-121 and WS-122 have their own scope.

## Verification

EN60 ran the 25 selected cases on the corrected three-file source set (832FE087). All 25 passed, with zero ignored and native and outer exit 0. Result 983C1ECD was independently joined by Warden. The older 152-case results predated the relevant source changes. Live presentation behavior was outside this check.

## History

- 2026-12-29 09:01:04.932 UTC — EN59 failed before tests executed.
- 2026-12-29 09:03:25 UTC — EN60 passed; elapsed to focused result was 140.061 seconds.
- 2026-12-29 09:10:19 UTC — Recorded closed for the compilation defect.

Warden independently joined the corrected EN60 result to the SV72 and DB124 changes. WD82 recorded the stale 152-case receipts and scoped ES65 receipt reuse with both 200,000-tick workloads unchanged.
