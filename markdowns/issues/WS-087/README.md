# WS-087 — Correct the device-free release scope in LIVE-01

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Evidence

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The EV54 LIVE-01 draft had a stale introduction for D-30 that misstated the device-free release scope.

## Repair and review

EV63 corrected the scope while preserving the server and worker requirement. The revised draft distinguishes the ordinary artifact and startup checks, the separate scenario obligations, and actual Full acceptance.

## Verification

MAIN independently matched EV63 candidate 17FC5EC2 to session gates 95905B7D, with 14 ordered handoffs, 16 runtime IDs and all ten S1–S10 rows. The review retained the outstanding ABI refresh and separate actual runtime requirements. Historical closure applies to candidate publication.

## History

- 2026-12-29 — MAIN identified the stale draft wording at 03:27:05 UTC and independently reviewed the corrected candidate at 03:30:54. Warden closed the publication scope at 03:32:41. EV54 was superseded for this draft only.
