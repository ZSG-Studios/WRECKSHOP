# Stage 0 plans for Linux, local packages, and the editor viewport

**Result ID `S0-plans`. Stage 0 planning deliverable reviewed.** This record
covers the three plans required by the [delivery order](../delivery.md).
It provides no implementation or release verdict.

For current work follow the [Windows-first qualification plan](../audit.md#linux-setup),
[local package lifecycle](../packages.md#activation-and-recovery) and
[native Bevy viewport](../editor.md#viewport-trial). The review below
records the original snapshots only.

## Review record

| Plan snapshot | Author | Independent reviewer | Reviewed source and outcome |
| --- | --- | --- | --- |
| Linux CPU and headless | Headless server planning | Build and tooling review | Reviewed against `6acf32dc` and accepted with two command corrections, both present in the verified snapshot. |
| Local packages, revision 6 | Package delivery planning | Package safety review | The plan cites `740a3238`. The initial review against `2999933b` raised gaps. The revision 6 review approved the plan by inspection after the release-gate and setup cases were corrected. |
| Editor viewport, revised | Viewport design | Client experience review | Approved as Stage 0 planning. The text includes the review’s start/end frame intervals, physical pixel-size observation, matched baseline, observer-mode exclusion, and click forwarding. The historical source revision was `7321f20018618a6258abf3b194d080981ca1e3d5`. [D-18](../decisions.md) superseded this design. |

The SHA-256 values below were verified against the three plan snapshots.

| Snapshot | SHA-256 |
| --- | --- |
| Linux | `FA2606CA61E6B8C0D9D4DB0D8DEAFB9B62ACEE912D29BC55DA36DC1E7FE9E7C8` |
| Local packages | `D8ACB417A19A43B97AE772880D4ACD012D5C5C663A2893A9D1D27A5993636009` |
| Editor viewport | `B2B02627C0366C23B74BDDF1DBA412BB9BD43A711CE9205914C234605C06DF56` |

Earlier decision and delivery cross-check: `03207c04f097c606fee4c61750b207a70c85412f`.
The Windows inputs declare Rust `1.101.0` and
`x86_64-pc-windows-gnullvm` under D-10. D-21 and D-22 recorded the single-implementation rule and the nine guest languages.

**Planned operations executed in this record:** 0. The Linux plan records
three earlier successful dependency-graph queries at `6acf32dc` using a
populated cache. Those results cover dependency resolution only.

## Scope of the review

Release QA independently reviewed the assembled record against the delivery
and setup rules at `75ac6fe24845aa219565317ec1e8922078b32012`. The project lead
accepted the Stage 0 planning deliverable. No platform qualification,
installation, recovery or editor trial was run as part of that review.

## Linux CPU and headless

The reviewers covered offline setup, role separation, the guest worker,
headless shutdown and cross-platform sessions. Linux remains a launch
requirement under [D-25](../decisions.md). Its qualification is deferred.

## Local packages

The review covered installation without changing the active selection,
profile activation, rollback and removal. Its negative cases included an
invalid library, a missing movement dependency and absent recovery history.
The [package trial](../packages.md#activation-and-recovery) owns the
current cases and release requirements.

## Editor viewport

The review covered a single authoring window, matched frames, sizing,
input, accessibility, device recovery and teardown. No viewport qualified
in Stage 0. [EDIT-01](../editor.md#viewport-trial) governs the native
Bevy editor and its acceptance criteria.
