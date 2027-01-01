# WS-267 — Build-consumer inventory omitted a launch-test unit

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Test Infrastructure

**Closed UTC** 2027-01-01

**Archive UTC** 2027-01-01

## Finding

The build-consumers positive control refused the unlisted `launch-terminal/units/early-ticket.lua`. Original `687E5422` exited −1 with 0/71 completed. A separate prestart refusal was retained.

## Repair and review

[Repair](repair.md) · [Review](review.md)

Test Infrastructure added the D489 entry to `tools/tests/suites/build-consumers/consumers.json`. The reviewed postimage was `96A2B0CA` on `ab733dc0`. Independent source and case review checked all 284 leaf records, and operator review joined admission, signed terminal and release.

## Verification

[Verification](verification.md)

Windows rerun `0C658AD1-8968-4060-8F29-E4AC8434DCCC` passed 71/71 in order. The positive control returned no findings and the required refusal controls passed. Master `8B773FE7`, terminal `4F7B293B` and carrier `8ED0E459` recorded native zero and drained streams. MAIN rehashed all three source maps, each 332/332.

## History

2027-01-01 — MAIN accepted the closure at 09:40 UTC. B12 and B27 retained separate proof requirements.
