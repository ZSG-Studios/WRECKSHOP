# Repair

[Overview](README.md)

On 2026-12-30, Wasm Worker integrated cleanup observation in `tools/pipeline/domains/backlog/rust.lua` and controlled unwind coverage in the existing script-guest Rust case. The runner writes cleanup state once, treats a dirty result as failure, keeps the original reason if receipt publication fails, and leaves fixture deletion to the fixture owner. The registered script-guest selector later gained two injected outer failure branches.

## Applied source

Applied source: [`tools/pipeline/domains/backlog/rust.lua`](../../../tools/pipeline/domains/backlog/rust.lua), runner `B9AEAC81` → `30D0B6D2A2F20A0C218E3605704AE2DD3F8CAFF748307C466CE8FEFA2A07F8E2` for the failure control. The existing [`script-guest test`](../../../game/runtime/addon-worker/src/cases/check/the_command_runs_the_cases_for_a_script_guest.rs) was reviewed at `DCD7FD45D817D80735828C402388923712B73F6A735D5459336F99B8A0B00AE2`; its previous bytes are Unknown in this record.
