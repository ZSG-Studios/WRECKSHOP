# Repair

[Overview](README.md)

Testing & Validation corrected the stale release-check fixture for the separate incompatible profile. Review also caught and corrected the missing space in the check.

## Applied repair — 2026-12-31

Testing & Validation applied the fixture correction in `tools/pipeline/domains/launch/trial_release_checks.lua`, reconciling the old assertion of 27 with the profile inventory. Tooling's first accepted readback recorded 30 paths in that later run. The replacement run binds the changed `tools/pipeline/domains/launch/trial_rust.lua` and `tools/pipeline/domains/launch/trial_rust_receipt.lua` inputs after both invalidated the first receipt. Exact per-file before/after hashes are Unknown in this record. Replacement result identity begins `50857CAF`.
