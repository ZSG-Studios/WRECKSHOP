# WS-299 — Account for project-wide specialist slots

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** MAIN

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The scheduler resolved the older team-prefixed titles and had no project-wide accounting for reserved, starting, active, paused or retiring temporary specialists. The new roster needs one unambiguous title and thread per assignment.

## Repair and review

Build · Packaging integrated exact base resolution and a shared 16-slot pool. QA Infrastructure supplied the fixture. Independent review found a skipped malformed row and missing capacity assertions. MAIN corrected both, integrated the passive missed-check decision and obtained a second independent review. The resolver keeps unaffected base owners available at capacity and excludes Voice and Watchdog from assignment routing.

## Verification

The original Windows offline checks passed 10/10, including the 16/17 boundary and recovery controls. The current scheduler suite A42B1CB3 passed 109/109 with all 163 source pins and original case receipts matched. The sealed current roster proof independently confirmed five occupied temporary slots. One real temporary chat was created, archived with KEEP, restored under its original title and ID, and archived again after a single recovery wake and fresh review. Zero temporary slots remained occupied. Pauses, denials and the loss of every active turn were simulated. The exercise granted no ongoing monitoring authority.

## History

- 2027-01-01 · Opened for the base-team and specialist roster transition.
- 2027-01-01 · Integrated the resolver and completed the scoped repair phase. Independent review, offline proof and live migration remain pending.
- 2027-01-01 · MAIN integrated the reviewed corrections, verified the two-entry roster and completed the bounded recovery exercise.

- 2027-01-01 · Warden matched the two independent source reviews, current scheduler proof and the bounded same-ID recovery and KEEP retirement before closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
