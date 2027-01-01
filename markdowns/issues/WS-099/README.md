# WS-099 — Full normalization needs reviewed application evidence

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Engine
**Next** After a credited Full original closes, run live-normalize with its five plan fields and independently reviewed application evidence.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The existing Full normalization route could supply the five plan fields but could not pass the separately reviewed application evidence required by the reader. The plan fields are `PlanSha256`, `OriginalPlan`, `Expected`, `AnchorLeadTicks` and `AnchorSourceTick`.

## Repair and review

The [Full plan bridge](../../../tools/pipeline/domains/gameplay/plan/bridge.lua) passes the independently reviewed Plan and Application envelope to the production reader and checks the exact script references for A:1, B:1 and B:2. The bridge SHA-256 is `9177B39EE01668304CBF184DE976B596ED55EA7CB362E9B6775800DC35883157`. Client reviewed which controls exercise production. Testing and Validation reviewed the production reader cases. The production bridge and foreign-header controls are the relevant checks. The remaining earlier companion controls retain their original scope.

## Verification

The earlier `CD60F126` suite passed with 17 of 452 pins since changed. On 2027-01-01 the B/16 ordinary result recorded passing production-reader leaves for `closed-review-preserves-script-pins` (`FCCA78B1AEC05632B6C1F661E393F6C8689FCA226FAF919C128513416D66CD8E`) and `foreign-full-application-header` (`67910D699148328E1313C63B706736BBFD299C3549EB290A42EBE9E947D47378`). Keep each receipt with its source vector. The second case's historical scope does not establish a specific refusal for `header.schemaVersion`.

After a credited Full original closes under the existing Stage 1 release, use its exact five plan fields and separately reviewed application evidence for a real `live-normalize` pass. Join the source, script and application evidence to the original role and final application result. Live normalization result and closure reviewer are Unknown.

## History

- 2026-12-31 — Recorded integrated bridge and production-reader control. Distinguished seven companion controls from the production route.
- 2027-01-01 — Recorded the two ordinary reader receipts. Successful normalization of an original Full run remains due.

Original register intake (date of original finding Unknown).

> The existing Full normalization route can supply the five plan fields but cannot pass the separately reviewed application evidence required by the new reader.

> Testing 31 Dec, final offline review: `closed-review-preserves-script-pins` (31D811B6) and `foreign-full-application-header` (DEA443A0; `header.schemaVersion` has no refusal) current. Owed: a real `live-normalize` pass. Earlier: Client returned seven of the eight `gameplay-full-plan` cases as no evidence about the product; only `closed-review-preserves-script-pins` 9cf029a4 counts. One new case is being drafted. Earlier: FIXED, UNPROVED on current inputs. The companion route and production-reader control are integrated (`gameplay/plan/bridge.lua`). `CD60F126` passed `gameplay-full-plan`; 17 of 452 pins differ since. Rerun the eight companion cases. A real `live-normalize` pass needs a successful Full original.
