# WS-086 — Reject displaced encounter evidence references

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Testing & Validation and Shared

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The ordinary encounter candidate accepted displaced journal application and mismatched physical-line references in three independent controls.

## Repair and review

QA60 corrected the ordered Host journal and physical evidence checks. SH34 independently replayed all three counterexamples against the composed candidate. Voice then checked the shared predicate in both the fixture and production callers.

## Verification

Ordinary D104-CUST DA32F1A6 passed 43/43 in encounter selection 3, 37937F03. The five matched cases covered physical contact through cue publication, either recipient publication order, the displaced application block, and shifted B baseline and cue references. Voice confirmed the originals and exact refusals on source pins 5E3F5C23, D8E724CB and 3F12E86C. Later simulator changes did not affect these predicates. CONTACTR subsequently matched the same five cases in its 289-case result. This closure covers the three offline counterexamples; live chronology remains a separate requirement.

## History

- 2026-12-29 — SH34 independently resolved the three candidate counterexamples; integration was still pending.
- 2026-12-30 — Warden closed the installed offline scope at 16:33:52 UTC after D104-CUST.
