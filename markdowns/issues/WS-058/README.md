# WS-058 — Reject Boolean values in supplemental encounter fields

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** QA, with Physics review

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

Four inert cases accepted Boolean values where the supplemental encounter adapter required typed fields. Actual ordinary payload delivery remained a separate obligation.

## Repair and review

QA47 corrected eight authority, cue and denial/restore fields in the adapter. Physics independently reviewed the exact candidate `622E0AC5` and the original encounter shape.

## Verification

The focused result included two original positives, seven original refusals and eight independent Boolean-coercion refusals. The verdict took 141.660 seconds from reproduced defect, exceeding the 120-second target. The authored encounter and distinct denial and restore observations remained due under [WS-048](../WS-048/README.md).

## History

2026-12-29 01:42 UTC. Corrected adapter and focused verdict recorded. 2026-12-29 02:12 UTC. Warden closed the supplemental adapter scope.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
