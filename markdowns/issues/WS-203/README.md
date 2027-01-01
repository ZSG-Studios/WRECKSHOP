# WS-203 — Restore parse-only checks for the Lua source set

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Workflow Tooling

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

PL5 assigned a local variable whose name collided with read-only HOME under PowerShell case folding. The wrapper failed before starting Xmake. PL5R 18EDD1E7 cleared that collision but its parser import required unavailable LuaJIT support. It parsed zero files (C4FF87F3). PL5S stopped before launch at the seven-pin preflight.

## Repair and review

The corrected wrapper avoided the reserved name. The replacement parser route checked transformed inputs without activating the scripts. Review 5C56A799 covered the variable collision. MAIN independently matched the ordered source and transformed rows and both streams.

## Verification

PL5T receipt 3F0CAB6A on manifest ABB17DCF recorded exit zero, 629/629, stdout 2B91ECED and empty stderr. Both the nonactivation return control and the malformed-input refusal passed. This establishes syntax coverage only.

## History

2026-12-30 — Warden closed on PL5T. The earlier failures and zero starts remain recorded. A later layout change altered one probe. PL6 on 59CB9202 returned zero with 628 unchanged probes. Changed parser inputs need new syntax evidence. No project test or gameplay result follows.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
