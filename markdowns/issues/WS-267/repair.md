# Repair

[Overview](README.md)

## 2027-01-01 · Implementation

The correction was restricted to the D489 inventory entry for an already registered launch-terminal unit. The separately scoped B12 and B27 paths stayed outside the repair.

## Applied changes

Applied D489 in `tools/tests/suites/build-consumers/consumers.json` on `ab733dc0`, resulting SHA-256 `96A2B0CA2BD44C53F37C43753A5F83F9AEB0C9DC013400B8C89C275F950C1691`. The D489 row classifies the existing `tools/tests/suites/launch-terminal/units/early-ticket.lua`; the unit itself did not need a change for this finding. The exact manifest preimage is Unknown in the closure evidence consulted here.
