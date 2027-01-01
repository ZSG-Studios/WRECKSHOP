# Verification

[Overview](README.md)

2027-01-01 · Source comparison, installed readback and diff whitespace checks passed. Execution on the installed inputs is pending. This consolidation was prompted by duplicate source, with no original runtime failure to reproduce.

After J12’s independent review and a fresh exact Windows release from MAIN, verify the following existing selectors.

- `launch-trial-rust/client-wrong-magic-reserved-status-and-zero-identity-refuse`
- `launch-trial-rust/server-wrong-magic-reserved-status-and-zero-identity-refuse`
- `launch-trial-rust/incompatible-client-wrong-magic-reserved-status-and-zero-identity-refuse`

Require a passing result for each role against the installed leaf and shared declaration in [Repair](repair.md). All three descriptors retain the native test name `runtime::launch::gameplay_entry::wire::tests::wrong_magic_reserved_status_and_zero_identity_refuse`. The role, feature set and physical leaf distinguish the selections. Use the exact reviewed role harnesses and retain their terminal and selection evidence.
