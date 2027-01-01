# WS-071 — Validate trial terminal row order

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Shared

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The trial terminal projection could accept invalid ordering or incomplete metadata instead of demonstrating that the final authority commitment preceded the terminal result.

## Repair and review

The projection now joins the original authority journal order and final lane commit. Pre-stop uses an ordered complete prefix. Post-stop requires a complete matching footer and terminal metadata.

[Repair](repair.md) · [Review](review.md)

## Verification

Independent synthetic replay accepted both ordered legs and verified eight negative outcomes. Real writer flush and original role terminals remained WS-067.

[Verification](verification.md)

## History

Closed on 2026-12-29 at 03:00:01 UTC for the integrated synthetic terminal projection.
