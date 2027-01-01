# WS-025 — Startup physics evidence was missing or partial

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Physics; QA and independent Physics review

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

NET42 lacked the required first startup physics samples. NET49 recovered the fixed startup prefix but failed later and left partial streams, preventing the complete same-session startup evidence join.

## Repair and review

PH24 applied the source correction after QA30 review and the ES27 input freeze; ES28 passed eight existing cases without first-fence execution credit. PH28 independently evaluated PH21 original window rules against the complete NET54 terminal, bound to EN45/PK32. A first PH28 readback incorrectly required the origin entry sample; it was corrected to the observed origin return without moving the window or altering evidence.

## Verification

PH28 passed all 27 updates and six committed authority ticks, both dimensions and both tick-one before/after pairs, including 22 zero-visit fences and one two-visit update. Complete ledgers contained 49,648 update and 29,830 authority rows with zero drops. NET54 result: ED582D40F2B47294114B91E5DC64E638C053DED5BA81DE3EBA746B83E20B7283. Host identity: E91568D3F8F332350EB01E2D911C524E7E13248985707EE6F7F7A5B4CA5B35D2. Focused pass recorded 2026-12-29 at 00:42:53 UTC; Warden closed at the 02:12 reconciliation.

This is a historical closure on the stated inputs and scope, not a current-source pass. Later changed inputs require matching qualification of affected checks. Remaining blocker within this recorded closure: none recorded. Next decisive check: Unknown until an affected input or requirement changes and MAIN releases its reviewed batch.

## History

2026-12-28: NET42 missing evidence and NET49 partial data retained. 2026-12-29: NET54 supplied the complete tuple; PH28 independently verified the unchanged startup window. The repair exceeded the turnaround target; the closure does not widen physics or whole-Full acceptance.


[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
