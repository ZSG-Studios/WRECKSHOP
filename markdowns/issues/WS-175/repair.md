# Repair

[Overview](README.md)

On 2026-12-30, Native Guests updated the managed replay to join 17 compiler proof records with payload and worker evidence. The registered control rejects foreign, missing, inconsistent-start or late compiler evidence and a changed payload. The first replay needed a suite-keyed JSON envelope. After that correction, full Git identity drift required a fresh producer before replay could qualify.

## Applied source

Verified applied replay control: [`tools/tests/suites/discovery/cases/guest-replay-identity.lua`](../../../tools/tests/suites/discovery/cases/guest-replay-identity.lua), postimage `4F8526D5E5D71EDFE2C0A96FE96149BB25C7BF8D70C5520BAB6E33CE9D3C5E69`. The production compiler and worker join is in [`backlog/guests.lua`](../../../tools/pipeline/domains/backlog/guests.lua) and [`backlog/managed.lua`](../../../tools/pipeline/domains/backlog/managed.lua), applied source identities `6AA2C4CF` and `F534A638`. The exact previous combined source bytes are Unknown.
