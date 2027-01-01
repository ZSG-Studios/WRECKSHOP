# WS-275 — H12 compile stream drain

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** J10, with Testing & Validation review

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The WS-063 H12 primary compiler exited zero, but the carrier reported streamsDrained=false after ambiguous PowerShell WhenAll overload selection. The compile receipt could not admit the tests.

## Repair and review

J10 prepared separately joined stream drains after original terminal B300210B reported incomplete drain. J20's released recovery used runner 0801011E and packet F00AA8D0. Both redirected copies start before the carrier waits. The retained result identifies the real compile and contingent test phases separately.

## Verification

Closed at the dedicated compile-carrier scope. Signed compile and test both exited zero and drained. Four controls passed on fresh image 4E66CE47. Recovery 7E090C64 is bound to the exact compile and test pair. Preserve original incomplete drain B300210B. WS-063 physical and live continuity proof is separate.

## History

- 2027-01-01 · Warden verified the accepted closure for this issue.
- 2027-01-01 · Preserved the original incomplete-drain carrier.
- 2027-01-01 · Verified the corrected isolated compile and four-control result, with no new closure recorded in this checkpoint.

2027-01-01 · J34 reviewed the original readback and distinguished compile-first admission, full dep-info paths and correct output locations. J20 used separately released compile and contingent test phases. Warden rehashed the 15 pinned outputs and matched both signed terminals and the same fresh image. No re-review applies while those inputs and the scope match.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
