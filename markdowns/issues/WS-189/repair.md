# Repair

[Overview](README.md)

**2026-12-30.** Engine Suites corrected layout source traversal so five registered stream-publication descriptors can declare the exact same suite-local native adapter. The checker validates the adapter as a nonempty regular file under ordinary ancestry and retains the existing same-name companion and stray-file checks. Test Infrastructure owns the registration and capture list.

## Source identities

- `tools/tests/suites/layout/cases/registered-sources.lua` checks the exact five-descriptor mapping from `tools/tests/suites/launch-entry/suite.json` to `tools/tests/suites/launch-entry/fixtures/stream-publication-native.lua`. A controlled missing adapter or linked ancestor refuses, even when the intended target file exists.
- `tools/pipeline/core/verification_sources.lua` on the accepted L11 collector basis `007E4623` captures the shared fixture. The exact before and after layout-case digests and commit are Unknown in the closure record used here.
