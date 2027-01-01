# Repair

[Overview](README.md)

Workflow Coordination split eligible helper-only pickup from primary availability. It also made the primary choice exact for zero-helper work and kept grouped unsent recovery and verified numbered publication in the portable scheduler. During the 2026-12-29 review, manual assignment remained the fallback until actual pickup and control results were available.

## Source changes

Applied public references are [tools/pipeline/domains/scheduling/planner.lua](../../../tools/pipeline/domains/scheduling/planner.lua), [tools/pipeline/domains/scheduling/delivery.lua](../../../tools/pipeline/domains/scheduling/delivery.lua), and the [workflow-scheduling suite manifest](../../../tools/tests/suites/workflow-scheduling/suite.json). Checkpoint `dca92ed003215a5b0d636b6ec38d0a2bb7827043` includes planner blob `e628bfa6f16e9b5f79f0eb04e5e7d4ae76d8f7aa` and delivery blob `01b336cb926eabb4da5d198dbeabd2681c3f1bfa`. The former separates helper-only parents from primary seats; the latter retains numbered delivery and grouped recovery. The exact earlier script preimage is unknown.
