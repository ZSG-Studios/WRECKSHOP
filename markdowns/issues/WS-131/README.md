# WS-131 — Pair display settings with the original B application

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Tooling & Builds

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

EV76 found that the display reader could pair the original B application using the wrong chronology. A later retirement of B could invalidate an earlier, valid settings relationship.

## Repair and review

TB74 limited the native application match to the complete, ordered prefix preceding the unique settings record. The reader retained the entire journal for the numeric comparator, including later retirements. The reader changed from EAE9A092 to 3D2C72FFB68329490EC134C5D0A211782E96633AE4B190A4C17EBA5ED5C0BAB6.

## Verification

The installed focused check passed 16 prior inert cases and five added controls (28623EC3). It refused invalid ordinals, incomplete accounting, duplicate settings and retirement before settings. It accepted the valid prefix with a later original-B retirement and preserved the 25/44 output shape. Warden recorded the independent disposition. Full runtime remained separate.

## History

- 2026-12-29 09:17:24.391 UTC — EV76 reported the pairing defect.
- 2026-12-29 09:19:03.431 UTC — TB74 installed the fix. The focused verdict followed at 09:19:24.150 UTC, 119.759 seconds after the finding. Independent readback followed after 142.051 seconds.
- 2026-12-29 09:23:13 UTC — Warden recorded the scoped closure.
