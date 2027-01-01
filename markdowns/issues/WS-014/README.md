# WS-014 — Held-frame successor eligibility

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Rendering & UI

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

A frame-control candidate needed the matching held completion and its immediate valid successor before it could spend a candidate. Missing, crossed or ineligible successor evidence must not count.

## Repair and review

UI22 requires the exact held frame/recorder/epoch association and a real application sample with both frame numbers advancing by one in that epoch. The focused case covers missing successor, wrong recorder successor, wrong or absent completion and a valid path; strict-pair eligibility rejects a fixed-visit successor. CL32 independently joined the focused tests, UI22/23 builds and NET37 observations.

## Verification

Warden closed 2026-12-28 22:28:31 UTC at this regression boundary. ES22 passed the four relevant focused checks within an eight-pass batch, zero failures or ignored. Terminal 7AB5A0676192646A93C12235DF87E991578F1988397DED0E340BEE0793956CE0; stdout 12DFA24BC478354B3558B10CFDB4739505EFA43AB5492DCEDF0362720B6734E1. Exact tests include candidates_wait_for_matching_hold_completion_and_successor and hold_completion_preserves_strict_pair_eligibility. Reviewed frame_control.rs 9114953086BBBC9079E5745E025B41C0C2978656776CBC657A23B0A06AD449EA. Actual held frame and immediate successor were retained. This does not close separate WS-003 visual acceptance or WS-020 pose discrepancy.

This is historical closure on the stated inputs, not proof for current changed inputs. No additional check is owed for this closed scope. Only a newly established affected change or regression would require a newly assigned check; unchanged historical checks need not be repeated.

## History

2027-01-01: Created this retained public detail from the hash-joined Warden disposition and scoped original reviews. No individual intake row was available in the historical register inventory. Missing facts remain Unknown. No new execution or reassessment was performed.

Original closure disposition (historical):

2026-12-28 22:28:31 UTC · Closed WS-014 and WS-015 at their scoped regression boundaries after CL32 matched four passing focused ES22 tests and actual UI22/23 builds and NET37 observations. Actual held frame and immediate successor are present. Contact precedence is proved at its application call site and under competing-ready fixture conditions; the live run did not produce a simultaneous competing-ready Contact. WS-003 remains open. New distinct issue WS-020 is the Contact pose join at 7.519 mm vs 1 mm; MAIN assigned CL33 and independent AS19 directly.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
