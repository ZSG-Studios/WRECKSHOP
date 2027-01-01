# WS-017 — Restoration final-poll deadline

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Server

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

The ordinary restoration caller could classify a late final observation as timely. QA27 retained the 499-to-501 ms oversleep finding; a fresh observation after the deadline must not become an in-time success.

## Repair and review

The corrected ordinary caller rechecks its deadline after observing the result. SV33 uses a 1 ms sleep cap and preserves pending restoration without a fresh poll; restoration success observed exactly at the 500 ms boundary is Late. Release QA RQ44 and Server SV35 independently reviewed the actual caller and selected proof on revision 514206316272f87f36adf7be711e82b1d9e206b3. The ordinary 5-second source has its post-observation recheck; the fixture does not simulate its exact 5-second boundary.

## Verification

Warden closed 2026-12-28 22:38:08 UTC at the exact Windows component boundary. The combined 25/25 named checks passed on one server-only binary 27757C024515EC6ACE2CD7021CF832BF4A96C4A6CE68AC7A3687D2731B313FCA. Timing 8/8 receipt 56424D2CE58A64CD3F1167F1C651F9BCB6291300BC7E029EF9CE1C653BACF732; restoration-job 6/6 receipt 860E9F7554DAD15C8F36B1B4FF4EE9107000BB3FDFF14432AA60711513F55669; stop 1/1 receipt BAAEAE0EE76CF2155CC445D5D24F1C690A1A1D6396B7690231FD6A86D9F82CC6. Preserve QA27 failure and exact inert scope. No live returned-worker disposal, scheduler timing, genuine Host restoration or Full acceptance is established.

This is historical closure on the stated inputs, not proof for current changed inputs. No additional check is owed for this closed scope. Only a newly established affected change or regression would require a newly assigned check; unchanged historical checks need not be repeated.

## History

2027-01-01: Created this retained public detail from the hash-joined Warden disposition and scoped original reviews. No individual intake row was available in the historical register inventory. Missing facts remain Unknown. No new execution or reassessment was performed.

Original closure disposition (historical):

2026-12-28 22:38:08 UTC · Closed WS-017 and WS-018 for exact Windows server component and selector defects. MAIN, Server and Release QA matched 25/25 named native checks across five disjoint groups on one server-only image. Late final-poll outcome and cross-selector refusals passed their respective controls. RQ44 and SV35 retain failures and test scope. Genuine host restoration and both-player Full remain open under WS-001/007.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
