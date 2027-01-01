# Repair

[Overview](README.md)

TB74 limited the native application match to the complete, ordered prefix preceding the unique settings record. The reader retained the entire journal for the numeric comparator, including later retirements. The reader changed from EAE9A092 to 3D2C72FFB68329490EC134C5D0A211782E96633AE4B190A4C17EBA5ED5C0BAB6.

## Source changes

TB74 applied the fix to historical `tools/live/session/full-display-review.ps1` on 2026-12-29 at 09:19:03.431 UTC. Checked preimage EAE9A092C285EF3833F0DA73AD6D565317A54C3C74BDFAB219D99311B695DB54 became 3D2C72FFB68329490EC134C5D0A211782E96633AE4B190A4C17EBA5ED5C0BAB6. The change selects the native application from the complete prefix before the unique settings row, keeping the entire journal for comparison.

## History

- 2026-12-29 09:17:24.391 UTC — EV76 reported the pairing defect.
- 2026-12-29 09:19:03.431 UTC — TB74 installed the fix. The focused verdict followed at 09:19:24.150 UTC, 119.759 seconds after the finding. Independent readback followed after 142.051 seconds.
- 2026-12-29 09:23:13 UTC — Warden recorded the scoped closure.
