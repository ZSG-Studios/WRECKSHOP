# Repair

[Overview](README.md)

Tooling & Builds corrected delivery of streams and start/timeout callbacks through the Windows harness prebuild. The early setup failure must also report its stop to the caller.

## Applied repair — 2026-12-31

Tooling & Builds applied the handoff correction in `tools/pipeline/domains/build/cargo.lua` at `E5B141B9`. The focused registered implementation is `tools/tests/suites/launch-entry/cases/cargo-prebuild-evidence.lua`, reviewed after the fixture correction at `D87DF0BB`. Engine withdrew acceptance of the earlier fixture `C59C2BB0`. The pre-repair digest of `cargo.lua` is Unknown. The production repair and fixture correction address distinct failure points.
