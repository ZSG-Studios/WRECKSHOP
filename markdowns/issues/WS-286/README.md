# WS-286 — Retire the stale backlog tool name exception

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Integrated pending offline verification

**Owner** Build · Toolchains, with J26 assigned independent review

**Next** After J26 reviews the exact postimage and MAIN releases it, run the ordinary offline Windows x64 build-target/source-names case and join the original terminal and case receipt.

## Finding

The build target source-name check still allowed a legacy toolchain-name line in `tools/pipeline/backends/windows/backlog-tools.json`. That file is absent and the current source tree has no producer or other reader for it. The optional exception nevertheless read two live Windows pin manifests and derived a string that the current tree never used.

## Repair and review

The change is installed on main with base `eb71d7399093866ad031a41db1519c8a158bf0cc`. It removes only the unused exception and its two manifest reads from [target_source.lua](../../../tools/pipeline/domains/build/target_source.lua). Preimage `4E6B71D5`, postimage `02F815AC`. The author checked that restoring the removed block reproduces the preimage, including all supported exceptions and other check logic. J26's independent review is pending.

## Verification

No check has run on `02F815AC`. The direct consumer is the registered `build-target/source-names` case. A qualifying receipt must show one matching passing Windows x64 offline case on the exact reviewed bytes with successful native and supervisor completion. Prior B12 results used earlier source bytes.

## History

- 2027-01-01 · The read-only cleanup audit identified the absent file and its sole reference.
- 2027-01-01 · MAIN assigned the cleanup after the checkpoint backup. Toolchains integrated the exact removal and released it for independent review and focused verification.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
