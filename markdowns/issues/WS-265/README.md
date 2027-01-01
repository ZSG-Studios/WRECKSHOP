# WS-265 — Missing frame stamp fixture expected the wrong error

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Rendering

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

Rendering-physics stopped at case 48, `hold-absent-frame-stamp`, in `865B61D1`. The fixture removed the selected frame's QPC stamp, while its expectation named a missing unsigned frame key.

## Repair and review

[Repair](repair.md) · [Review](review.md)

Rendering kept the stamp mutation and corrected the case expectation to the missing positive QPC stamp diagnostic. The adopted descriptor hash was `AE5C1730`. Client reviewed the intended case, and Workflow Validation independently matched the installed descriptor to the original refusal path. The separate missing-frame-key draft did not replace the stamp case.

## Verification

[Verification](verification.md)

Windows rendering-physics `FD50F92B` passed 68/68 in order. The native request `1BA8E9F4`, case `3B06212D`, terminal marker `C3EEFB58`, selection `7F69A1EC` and master `D94C3E55` joined the corrected case to the run. The fixture run supplied no physical timing or live capture evidence.

## History

The grouped Warden history carries a 2026-12-31 date label for MAIN's grouped E-rerun closure. 2027-01-01 — Workflow Validation confirmed the original case and all 68 native result records.

2027-01-01 UTC archive date correction. The original rendering-physics run FD50F92B finished at 00:27:31 UTC on 2027-01-01. Independent review matched the corrected descriptor, all 68 leaf outcomes and the terminal by 00:38:53 UTC. The saved F register was independently read by 00:48:59 UTC with this issue removed. The grouped date label is retained as history. The qualifying original and the saved closure readback bound the closure to 2027-01-01 UTC.
