# WS-172 — Reject passing case rows with contradictory counts

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Test Infrastructure, with Workflow Validation review and MAIN admission

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The verification matcher could accept a passing case row whose top-level counts said zero executions and zero passes. This was found in source review. No live contradictory pass was recorded.

## Repair and review

The registry validates supplied counts both at the top level and inside the nested counts object during progress and final validation. Omitted counts remain valid for otherwise valid sparse rows. The control was extended to cover nested contradictions during progress as well as final validation.

## Verification

The ordinary Windows verification-contract failed-case check passed 1/1 (digest prefix `AEC63F01`) on registry `E064F62C` and control `60D3D3CB`. Engine Suites corroborated the exact contradictory top-level and nested refusals and the sparse positive. Warden matched the selected case to the ordinary master `C571E5DC`.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## History

- 2026-12-29 — Workflow Validation recorded the count mismatch and independently reviewed the initial correction.
- 2026-12-30 — The revised control covered both progress branches. The ordinary Windows selection passed, and Warden recorded closure at 15:55 UTC.
