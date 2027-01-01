# WS-135 — Wrapper distinguishes absent and empty process variables

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Warden

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

QA72 refused before launch because setting a process variable to null through the PowerShell binding left it present with an empty value. The setup required actual absence.

## Repair and review

The corrected wrapper uses explicit removal for an absent value, reads back process state, saves the initial state and verifies restoration on exit. Warden reproduced the old behavior and checked fragment 88B39141 without changing tracked tooling.

## Verification

WD85 verified all nine combinations of absent, empty and populated initial and temporary values, including restoration. The authorized QA72 recovery reached its EarlyMovement terminal 161.155 seconds after the refusal. This establishes wrapper recovery. The original strict frame-pair failure remains separate.

## History

2026-12-29. Original refusal at 09:54:30.901 UTC, recovery terminal at 09:57:12.056 UTC, Warden closed the workflow scope at 10:03:13 UTC.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
