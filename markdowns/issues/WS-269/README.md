# WS-269 — Source snapshot lost a terminal after process exit

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Startup and Selection

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The G1 snapshot `3CD1CEF5` recorded a successful Git branch command followed by process-observation error 5, with no branch terminal. Native and launcher cleanup records disagreed. The specific failed Windows API remains Unknown.

## Repair and review

[Repair](repair.md) · [Review](review.md)

Startup and Selection repaired the observer's handling of confirmed exit and unavailable identity, preserving refusal for an unproved exit and recording accounting on failure. Independent verification matched the updated supervisor and the retained six child captures to the ordinary snapshot.

## Verification

[Verification](verification.md)

The five controls `9D314C9B` passed, covering confirmed and unproved exits, drain failure accounting, first-error retention and unavailable accounting. Snapshot `664BC3C0-8BBA-4C81-8862-67EC04244B2F` matched the 60-entry source projection `93D6A644`. All six Git terminals had zero exit, complete accounting, empty post-stop jobs and no held handles. Native and wrapper drained, and handback `AC177171` confirmed release. Individual OS birth ticks and a standalone compiler freshness event were unavailable.

## History

2027-01-01 — G1 failed, then focused proof and the supervised snapshot passed. MAIN accepted the bounded closure at 12:15 UTC. Last12 startup remained separate.
