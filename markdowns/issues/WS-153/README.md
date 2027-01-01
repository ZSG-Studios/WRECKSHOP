# WS-153 — Recognize expected-panic Rust tests in layout

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Test Infrastructure and Engine Suites

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The Windows layout inventory failed in EN75 on 2026-12-29. Its recognizer skipped a registered timing test when `#[should_panic]` appeared between `#[test]` and the function declaration. The original failure receipt is `A99CACD2`.

## Repair and review

Test Infrastructure narrowed the expected-panic match to the timing test module. Engine Suites independently checked the TI114 change against the reviewed bytes `8FC92A4A`, including exact names, module and indentation matching, and the existing missing and duplicate refusals. The portable recognizer is in [layout_rust.lua](../../../tools/pipeline/domains/verification/layout_rust.lua).

## Verification

On 2026-12-30, D104-115R passed the registered `layout/rust-test-inventory` case. The Windows offline timing run T13AB returned zero from both the native process and its supervisor. The parent recorded 13/13, including the expected panic, and Warden rehashed all 13 child receipts against the terminal inventory. Terminal `A8B0E04A`, parent `9AAFEC4A`. This checkoff covers the recognizer and timing evidence. The related layout issues retain their own obligations.

## History

- 2026-12-29 · EN75 missed the registration. TI114 repaired it and ES82 verified the matcher statically.
- 2026-12-30 · T13R stopped at a compilation error with zero cases. T13U had 13 passing children and a refused parent, and T13AA never started because process visibility was unavailable. Warden closed the issue on T13AB at 17:27 UTC.

## Related records

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
