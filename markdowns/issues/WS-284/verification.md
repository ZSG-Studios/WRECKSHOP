# Verification

[Overview](README.md)

2027-01-01 UTC. Static readback verified the exact deletion and preserved caller inventory. Windows execution on the changed inputs is pending.

After J17 review and the applicable MAIN release, verify the affected registered paths:

- `launch-entry/cargo-prebuild-evidence` for ordinary Cargo artifact and helper handoff.
- `launch-entry/role-verification-cost`, `launch-entry/private-helper-binding-cost` and `launch-entry/private-helper-binding-cost-held` for published role binding and held helper checks.
- `build-target/compact-publication-binding` for explicit compact publication selection and refusal coverage.
- The applicable `launch-trial-rust` role selections for the original compiled artifact and co-located helper.

Use matching original evidence only where all relevant pins agree. The edited Lua file contributes to the published helper and role source hashes, so requalify ordinary, trial and compact receipts on the changed input before admitting dependent stages or launches. Preserve old receipts, and require exact new input identities, the real artifact and helper joins, and signed terminal results with original streams. No check was started by this change.
