# WS-117 — Require scalars in presenter timing comparisons

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Performance, Evidence and MAIN

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

Single-element arrays passed presenter timing comparisons intended for scalar identifiers and references.

## Repair and review

Performance corrected the typed comparisons to reject array-wrapped inputs and preserve unavailable results for missing sources. Evidence independently reviewed the original cases and analogous lifecycle checks. Existing valid scalar controls were retained.

## Verification

Ordinary Windows D104-CUST exited 0. Release QA independently matched master `891B8DC8`, four selections totaling 289/289 and final observations `8F00A6D9`. The WS-117 scope covered scalar, reference and timing counter array refusals, including six added lifecycle analogues and the unaffected presenter controls. Live timing acceptance remains separate.

## History

- 2026-12-29. Performance and Evidence reviewed the corrected comparisons.
- 2026-12-30. Warden closed the offline findings on the matched receipts.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
