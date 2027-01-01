# Repair

[Overview](README.md)

## Recorded finding and cause

The ordinary restoration caller could classify a late final observation as timely. QA27 retained the 499-to-501 ms oversleep finding; a fresh observation after the deadline must not become an in-time success.

## Recorded correction

The corrected ordinary caller rechecks its deadline after observing the result. SV33 uses a 1 ms sleep cap and preserves pending restoration without a fresh poll; restoration success observed exactly at the 500 ms boundary is Late. Release QA RQ44 and Server SV35 independently reviewed the actual caller and selected proof on revision 514206316272f87f36adf7be711e82b1d9e206b3. The ordinary 5-second source has its post-observation recheck; the fixture does not simulate its exact 5-second boundary.

## Record date

2027-01-01: Preserved from the issue overview without changing original evidence scope. Applicable historical dates and identities remain in the overview and verification record.

## Public change references

SV34 applied exact SV33 at revision `514206316272f87f36adf7be711e82b1d9e206b3`:

| Historical repository target | Before SHA-256 | Applied after SHA-256 |
| --- | --- | --- |
| `game/server/live/mod.rs` | `CA82BDD103141FCA5C0FED9A7FE9A4B01C40FACA95E95933C3BCA4ABC54D1C47` | `719FFFEB893B318560B39EF949ACE1BEEF8722B064638ABA434811851C71E113` |
| `game/server/sessions/stop.rs` | `044B2D891E9523B4CA83513BAEA24AF9C57A25673937F6017538764DC0946B82` | `C2057FEE5BF861F9773B8864C55757ED004C210CD3E8026D35A7970D29015DF3` |

The recorded adoption checked both input/output digests and reverse applicability. Rationale: one absolute cleanup deadline, capped sleeps, no fresh poll after oversleep, and an after-observation deadline recheck before claiming success. The five-second operator cutoff and shared 500 ms allowance remained unchanged. Exact added historical test: `server::live::shutdown_tests::cleanup_respects_single_deadline_and_keeps_late_results_separate`. Source identities are reviewable historical references; no code hunk is reconstructed from prose.
