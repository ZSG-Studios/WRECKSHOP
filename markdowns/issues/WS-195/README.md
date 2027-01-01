# WS-195 — Handle a missing list-only flag in run rotation

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Native Guests

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

Windows run rotation failed before starting the native command because strict readback treated the optional `listOnly` field as mandatory. Its absence means false for an ordinary record.

## Repair and review

Native Guests corrected the readback to handle an absent optional field. Test Infrastructure independently verified the proof and MAIN accepted it.

## Verification

Focused evidence `23C485C1` passed eight controls. Actual strict-mode rotation `082F5810` passed, with 55 terminal records, 206 empty claims and 61 archived files checked. The ordinary Windows run then completed with native and wrapper exit 0 and zero postflight errors, result `766ED7D4`.

## History

- 2026-12-30. Preserved zero-start refusal `EC641532`. Warden closed the rotation finding at 17:32 UTC alongside [WS-181](../WS-181/README.md), whose worker and Rust results were verified separately.
