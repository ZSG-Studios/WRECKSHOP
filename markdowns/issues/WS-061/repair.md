# Repair

[Overview](README.md)

**2026-12-29** A selected receipt must bind to the exact role-private Cargo harness and the role's defined case set. The intermediate positive native client summary could not repair a failing wrapper receipt.

## Patch and source record

**Historical applied runner.** The reviewed four-file intermediate patch was `4E6D8976`, with runner `B4E97148`. The final installed correction changed only `tools/tests/multiplayer/trial-rust-cases.ps1` to `B0C6C5B62C705E9194329491D21B4E4FE4AC4302105BB7D35EE9E5268F4D3456`, retaining the existing `xmake.lua`, `tools/tests/layout.ps1` and `tools/tests/expected.psd1` postimages. The change accepts the exact role-private Cargo `debug/build` harness layout only with matching emitted executable, role and unit identity; wrong role, wrong unit and wrong expected target continued to refuse. This script is a historical reference to the verified repair, not a current invocation route.
