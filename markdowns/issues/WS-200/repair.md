# Repair

[Overview](README.md)

2026-12-30 — Copy the manifest before the nested world snapshot is taken. Keep the same file in each isolated slot. Changing the expected error would leave the provider path untested.

## Original failure

Discovery stopped at case 46 in P1W6-W (F9572F7D). The outer snapshot listed the .NET pack manifest, but the nested world fixture lacked tools/addons/dotnet/pack/Cargo.toml. The snapshot read failed before the intended provider refusal. Layout passed 20/20. Discovery committed none of its 45 earlier observations.

## Applied changes

Applied in `tools/pipeline/domains/verification/discovery/sandbox.lua` (BAA3BEA5 → 69D0E875). The world branch checks that `tools/addons/dotnet/pack/Cargo.toml` is a regular file and includes it in the checkout list alongside `game/shared/world`. This supplies the actual snapshot input before the negative case. In the later 63A02B2E revision the same world branch is at lines 73–77. The startup change in that revision has separate evidence.
