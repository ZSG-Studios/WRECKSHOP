# WS-090 — Same-tick handoff and final movement settlement

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Server

**Next** After MAIN releases the original Steady run, verify same-tick ownership, final movement, handoffs, release and the stationary tail.

## Finding

ES52 showed that same-tick H12 handoff controls could take ownership out of order or prevent the last movement from settling. The earlier Steady check could accept an applied Move whose same-tick native commit showed no movement. A stationary tail could also change position between individually idle rows.

## Repair and review

The Steady reader binds the last applied Move to its original native commit by tick, request, direction and pose. It checks the full stationary tail against that position. The 3,588-move authored H12 input and the 4,487-move Steady fixture keep their separate roles.

[Repair](repair.md) · [Review](review.md)

## Verification

The corrected registered Steady case passed, covering six handoffs, final release at anchor +4497 and 60 stationary commits through +4557. The isolated differential retained the old false accept and verified the new refusals. Actual original ownership and settlement remain Unknown.

[Verification](verification.md)

## History

### Prior register intake

> ES52 showed that same-tick H12 handoff controls could take ownership out of order or prevent the last movement from settling.
>
> SV60 verified exclusive control slots in 24 inert assertions. PF53 prepares the resulting 3588-move input and PH40 independently verifies the expected path and boundary counts. Actual ownership and settlement remain required. BATCH-H2: `steady-mode-table` passed, qualified (some refusals accept any error).

### 2027-01-01

The isolated Steady differential preserved the earlier failure and verified the corrected refusals. The registered terminal-suite case subsequently passed on the matching reader and fixture. The weaker BATCH-H2 refusal qualification remains historical. Live ownership and settlement are still due.
