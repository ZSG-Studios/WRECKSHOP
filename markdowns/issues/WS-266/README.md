# WS-266 — Server release-stage fixture failed during preparation

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Daybreak, with Networking review

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

After the H-window builds, the server release-stage case `E0171901` failed during preparation, 0/1. The recorded failure did not establish the cause of the slow first server image start. That cause remains Unknown.

## Repair and review

[Repair](repair.md) · [Review](review.md)

The reviewed launcher and case repair updated `connection.lua` (`66F94345`), `reason.lua` (`B01B7258`) and the case (`70DFE173`), covering the preparation outcome and restoration of the original server publication and receipt. Networking reviewed the repair. Independent reviewers joined the final cold run and the launch-terminal originals.

## Verification

[Verification](verification.md)

The earlier warm pass `EB46AD0B` measured 94 ms and did not satisfy the cold criterion. Cold run `842005A6` passed 1/1, with a first server start of 7,750 ms against a 5,000 ms minimum and 162 ms provision within 10 s. Terminal `5DA253A9` and observation `DE8CE4DB` verified exit, drain and restoration. Launch-terminal `386CD4CC` passed 66/66. The only identified cold pin drift was a comment-only Cargo configuration change in `128a43fb`, with flags unchanged.

## History

2027-01-01 — MAIN accepted the offline closure at Checkpoint B. Live client and worker timing remained separate.
