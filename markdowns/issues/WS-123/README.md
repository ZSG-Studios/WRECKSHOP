# WS-123 — Require scalars in early contact evidence

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Tooling & Builds, Reproducibility and MAIN

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

The contact closure could accept array-wrapped early capture references, peer references or script digests where exact scalars were required.

## Repair and review

Tooling & Builds corrected the typed early-to-closed comparisons. Reproducibility independently checked 259 inert cases, including ten new refusals, with all 249 existing labels preserved.

## Verification

Ordinary Windows D104-CUST exited 0. Release QA matched master `891B8DC8`, four selections totaling 289/289 and final observations `8F00A6D9`. The issue's executed scope included ten wrapped early-field refusals, closed-prefix and caller controls, and the numeric-string refusal in the comparator. Separate live acceptance remains unchanged.

## History

- 2026-12-29. The array boundary was identified and the corrected comparisons were independently reviewed.
- 2026-12-30. Warden closed the offline finding on the matched receipts.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
