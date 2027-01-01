# WS-001 — Movement denial and restoration

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Networking, with Release QA and Wasm Host review

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The retained movement-denial/restoration failures are NET35, NET42 and NET49. The exact original implementation cause is Unknown; the closure explicitly does not attribute the result exclusively to EN43.

## Repair and review

The corrected original NET54 behavior restored movement, denied it within the authored window and restored it for both recipients. RQ60 and WH19 independently bound the same original observations.

## Verification

The 2026-12-29 02:12 audit reconciliation closed this issue at NET54 movement-denial scope: denial at tick 4931 before 4956, the no-movement checkpoint, successful native restoration and both recipients. At least 9251.5636 seconds elapsed from the earliest retained WS-001 failure to the focused live verdict. Exact final implementation digest: Unknown. Full display/cue and interrupted-worker capture failures were separate and remained open.

This is historical closure on the named original inputs only, not current-source qualification. Changed bytes require only affected review and verification to be refreshed. No new check is owed solely by this history migration; a changed affected input or newly observed regression is the trigger for reassessment.

## History

2026-12-28: NET35/42/49 failures retained. 2026-12-29 00:44:15 UTC: independent RQ60/WH19 verification recorded; product reconciliation still awaited. 2026-12-29 02:12: Warden recorded scoped closure.

2027-01-01: Dedicated public history page created from the cited Warden disposition. No execution, re-review or new closure credit. Original register snapshots supplied no individual intake row for this ID; unavailable facts remain Unknown.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
