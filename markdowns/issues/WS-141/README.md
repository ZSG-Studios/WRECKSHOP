# WS-141 — Startup preflight misclassified compiler activity

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Startup & Selection

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The Windows startup preflight stopped before invocation because it could not establish that visible compiler activity was disjoint from the startup inputs and outputs. The original refusal established no conflicting writer.

## Repair and review

Startup & Selection completed the process census in the approved execution context and attributed fourteen compiler processes to disjoint work. The recovery retained same-context visibility, exact input and writer checks, and the requirement to stop if ownership was uncertain. Engine Suites separately confirmed the predecessor publication. Warden reviewed the recovery against the original stop. A separate code fix is Unknown.

## Verification

Historical ST51 exited 0 with 40/40 startup cases, comprising 16 positive cases, 19 refusals and five controls. Result `CCEA93BC` and case log `07C10E31` bind that run. A comparison with ST50 found one changed input among 231, the native fixture owner at `7981863F`. The closure covers ST51's scoped recovery and its recorded inputs.

## History

- 2026-12-29 10:42:34 UTC — Preflight refused with zero startup invocations.
- 2026-12-29 10:44:25–10:45:46 UTC — The one approved startup run passed, 192.151 seconds from refusal to terminal.
- 2026-12-29 10:54:16 UTC — Warden recorded closure at the recovered startup boundary.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
