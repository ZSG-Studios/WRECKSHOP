# WS-127 — Require original cancellation and drain evidence

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Daybreak

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

Evidence found that the focused controls omitted incomplete and swapped observations. Completed tasks, acquisition, a zero-like exit and cleanup could appear in a record whose original terminal observation was absent.

## Repair and review

DB122 added four data-only cases across seven public snapshots using the unchanged DB121 observer. The controls included a complete observation, cancelled copies, a missing terminal and reversed original endpoints. MAIN independently read back the result.

## Verification

The complete observation produced ObservedInnerEdges. The incomplete case kept the result Unknown with null terminal and drain observations. Swapped endpoints also stayed Unknown after restoration and callbacks. The two separate review fields stayed null. Focused result 6E2717D8 reused 23 unchanged cases from earlier evidence. Actual cancellation, drain and live timing remained under WS-115.

## History

- 2026-12-29 07:35:51.142 UTC — EV71 reported the missing controls.
- 2026-12-29 07:38:26 UTC — MAIN independently read back the result. The focused verdict took 87.995 seconds and handoff took 111.330 seconds.
- 2026-12-29 07:39:04 UTC — Scoped refusal-coverage closure recorded.

Evidence identified the gap in EV71. MAIN independently read back seven snapshots at 07:38:26 UTC on 2026-12-29. The corrected historical WS-115 interval from 05:15:13 UTC to 07:37:42.472 UTC is 8,549.472 seconds. That supersedes the 26,549.472-second offset error in DB122. WS-115 retains its separate verification.
