# WS-162 — Record individual native test results

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds, with Verification review and MAIN integration

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The portable worker, world and ungrouped non-Windows server test routes reported command-level outcomes without exact per-case receipts. A successful command could not establish which tests ran or passed.

## Repair and review

MAIN integrated the original-log reader and case inventory and corrected the world receipt root. Verification checked the registered selector and receipt controls. The layout and inventory check established registration coverage.

## Verification

The historical ordinary Windows worker and world checks passed 88/88 and 24/24 respectively, with 14,938 input digests matched for each. Warden checked the original receipts and MAIN accepted closure. The separate P4 evidence (digest prefix `2E08344F`) was accepted by Daybreak. The ungrouped server route still needs separate Linux and macOS qualification when authorized.

2027-01-01 · UTC date correction. The earlier grouped history and archive metadata used 2026-12-31. 2E08344F finished at 00:05:03 UTC. The saved D0242CFC register already excluded this issue at the 04:01:31 UTC readback. These records bound the verified closure to 2027-01-01 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## History

- 2026-12-30 — The registered inventory and receipt controls passed. Ordinary Windows package execution remained due.
- 2027-01-01 — Original Windows worker and world results supplied the per-case proof used for closure.
