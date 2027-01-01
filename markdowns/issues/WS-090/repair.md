# Repair

[Overview](README.md)

Server verified the exclusive control slots in 24 inert assertions. Performance & Rendering prepared the 3,588-move H12 input. World & Physics independently checked its expected path and control-boundary counts, including the refused timing, direction and final-motion mutations.

The corrected [Steady reader](../../../tools/pipeline/domains/daybreak/steady_startup.lua) checks the committed tick, request ID, direction and before/after position of the last Move at a handoff. It anchors the stationary tail to the last real movement position. The [registered fixture](../../../tools/tests/suites/launch-terminal/units/steady-mode-table.lua) requires the named diagnostic for each mutation. World & Physics independently reviewed the settlement checks against the original movement producer. The reader, unit and [descriptor](../../../tools/tests/suites/launch-terminal/cases/steady-mode-table.json) matched reviewed SHA-256 prefixes 66FA18AD, 14A8D732 and D5EB69CC. Rebind the affected proof if those inputs change.

## Source changes

The applied reader and its already registered fixture are [steady_startup.lua](../../../tools/pipeline/domains/daybreak/steady_startup.lua) and [steady-mode-table.lua](../../../tools/tests/suites/launch-terminal/units/steady-mode-table.lua). The reader changed from SHA-256 prefix B211D441 to 66FA18AD. The unit changed from B189FF80 to 14A8D732. The old reader accepted an idle authority commit paired with an applied Move. The new check binds request, direction and the original before/after pose. The last committed pose then anchors every stationary tail row. The fixture adds the lost same-tick Move, missing tail and shifted tail refusals. Those changes were exercised by the corrected isolated comparison and the registered terminal run.
