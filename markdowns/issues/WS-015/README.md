# WS-015 — Ordinary and diagnostic capture arbitration

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Rendering & UI

**Closed UTC** 2026-12-28

**Archive UTC** 2026-12-28

## Finding

Diagnostic capture needed to yield correctly around an ordinary Movement write without overtaking ready Contact or claiming receipt before raw bytes were accepted.

## Repair and review

The production caller consults the writer ledger and permits diagnostic yield only after ordinary Movement raw receipt and while Contact is unavailable. An available ordinary request wins first. Focused controls cover competing-ready Contact, before-raw/null/unarmed refusals and the positive yield. CL32 reviewed the actual application call site and matched UI22/23 builds to NET37.

## Verification

Warden closed 2026-12-28 22:28:31 UTC for request arbitration. ES22 exact tests diagnostic_can_yield_after_ordinary_raw_receipt and diagnostic_cannot_yield_before_ordinary_raw_receipt passed within its eight-case batch; the two companion frame-control tests also passed. Terminal 7AB5A0676192646A93C12235DF87E991578F1988397DED0E340BEE0793956CE0. Reviewed frame_writer.rs 0EBC5600FE8CF48DD870B24BBDD60367AF223E1374715D869101C855981E1C2D and screenshot.rs 23B20D74F4174C2A3CBFA9DDBBEAE96851557DEF47EC6ECCDFC0E9B38002A272. NET37 supplied positive yield and ordinary capture completion, but no live simultaneous competing-ready Contact; that refusal boundary is fixture/call-site proof only. WS-003 and WS-020 remained separate.

This is historical closure on the stated inputs, not proof for current changed inputs. No additional check is owed for this closed scope. Only a newly established affected change or regression would require a newly assigned check; unchanged historical checks need not be repeated.

## History

2027-01-01: Created this retained public detail from the hash-joined Warden disposition and scoped original reviews. No individual intake row was available in the historical register inventory. Missing facts remain Unknown. No new execution or reassessment was performed.

Original closure disposition (historical):

2026-12-28 22:28:31 UTC · Closed WS-014 and WS-015 at their scoped regression boundaries after CL32 matched four passing focused ES22 tests and actual UI22/23 builds and NET37 observations. Actual held frame and immediate successor are present. Contact precedence is proved at its application call site and under competing-ready fixture conditions; the live run did not produce a simultaneous competing-ready Contact. WS-003 remains open. New distinct issue WS-020 is the Contact pose join at 7.519 mm vs 1 mm; MAIN assigned CL33 and independent AS19 directly.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
