# Repair

[Overview](README.md)

2026-12-31 — Daybreak placed the deadline check at the final process-start boundary so a previously prepared role cannot start after expiry.

## Applied source

The applied change is in [tools/pipeline/domains/launch/process.lua](../../../tools/pipeline/domains/launch/process.lua), reviewed at SHA-256 prefix `E5ED94C6`. The launch path rechecks the session deadline immediately before native process start. This covers time spent between preparation and start.

The registered regression descriptor is [tools/tests/suites/launch-entry/cases/expired-role-start.json](../../../tools/tests/suites/launch-entry/cases/expired-role-start.json), selected via `tools/tests/suites/launch-entry/suite.json`. The exact launch source preimage and historical descriptor digest are Unknown.
