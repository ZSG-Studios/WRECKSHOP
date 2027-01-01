# WS-126 — Include portable wire tests in the inventory

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Test Infrastructure, Engine Suites and MAIN

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The proposed inventory omitted two shared diagnostics wire tests by treating them as Windows-only observer cases. Both tests are declared unconditionally in the shared diagnostics wire code.

## Repair and review

TI86 (3984BCF7) corrected the portable count from 56 to 58. The Windows count remained 68 and the selected group counts remained 25/46/25. Engine Suites independently checked both receipt paths and the missing, duplicate and wrong-role refusals (ES63, control evidence 0DCED4C8).

## Verification

Selection 3 of the Windows x64 offline D104-115R batch covered both wire tests and the corresponding platform and role inventories. The seven original selections passed 115/115 (109 + 6), with terminal exit 0 and master receipt C571E5DC1122DD374649E446AFB82B0D7FE7B6A0360A782128A9C427E8805019. This result covered inventory and Windows execution. Linux and macOS runtime results are unknown.

## History

- 2026-12-29 06:26:34.812 UTC — ES63 independently reviewed the corrected inventory and refusal controls.
- 2026-12-30 15:53:15.175 UTC — D104-115R exited 0. Closure was recorded at 15:55:32.913 UTC.
