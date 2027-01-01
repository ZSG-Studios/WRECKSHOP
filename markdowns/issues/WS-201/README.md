# WS-201 — Match registration coverage to the 62 registered cases

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Testing Infrastructure

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

P1W7-W (F8DDB510, master 6A54AC52) failed registration-coverage CA5F66EA. The assertion expected 61 files and cases while the registry contained 62. The suite committed none of the 35 earlier passes.

## Repair and review

Fixture 9B05CFD7 corrected the exact count to 62. Engine Suites was assigned independent review. Separate review receipt Unknown.

## Verification

VC62 BCF5B10E on EE35FC36 passed 62/62, master AD9C6915. The required whole Windows P1 run B96332E5 then passed 300/300 including EC84590B, master 8D9C3B24, plan 1E6F1BFE, operator B812835D and aggregate 98A6E42F. Both exits were zero with clean postflight.

## History

2026-12-30 — Warden closed after the whole pass. The focused pass alone left P1 outstanding. A changed registration set requires comparing actual files and cases again before accepting the updated coverage assertion.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
