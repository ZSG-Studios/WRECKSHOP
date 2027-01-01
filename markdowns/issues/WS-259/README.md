# WS-259 — Fail suite cases with missing or invalid returns

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Engine

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

## Finding

A case that returned nothing did not give a useful failure identifying the case source.

## Repair and review

Engine updated the suite runner to require exactly one return value and name the source in the refusal. Testing & Validation reviewed the change and registration. The reviewed runner was `2326F00C` and the control was `D072A8C2`.

## Verification

`launch-terminal/case-without-result` passed in `184D04DE`. It entered the actual runner with no return, explicit nil, extra values, false and a valid pass. The control required the expected source-bearing messages and correct saved results. The receipt contains the repaired run only. These are historical results on the recorded inputs. Changes to the affected inputs require fresh proof of the corresponding check.

## History

- 2026-12-31 — The accepted repair was integrated before the full pass. MAIN closed the issue on Testing & Validation’s confirmation.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
