# Repair

[Overview](README.md)

2026-12-29. Engine Suites corrected the original cardinality mismatch. The portable launcher fixture aggregate declares the eight groups in order and retains each producer result count and transcript. Isolated-root execution follows [WS-039](../WS-039/README.md).

## Applied change and source references

The historical runner and fixture-input releases have postimages `7609CC7CFB9FF07CA8166EF9481FE6F3C2A5C67D886F403B9E79F1EB5A5DF0C9` and `91A8E1BC15C50CE1037391C7BC24D79597342C70F43A86BBE990A8E4EF657E50`, listed in that order in the owner release. The artifacts were identified as `runner-cases.ps1` and `fixture-slot.ps1`. Their full retired paths and preimage digests are **Unknown** in that release. The runner replaced singleton-output assumptions with named, ordered row checks; the fixture inventory added the direct producer and transitive source inputs.

The applied portable successor is [the fixture aggregate](../../../tools/pipeline/domains/launch/fixtures.lua), whose readback SHA-256 is `F52BF13BA56194FE11839E1956E803E7A9AD44E68207D4D51D29E0D04355FBD9`. Its producer declarations fix the group order and counts, and its transcript reader validates the observations and performance arrays. This source locator is separate from the original aggregate verification identities. Isolated-root allocation remains outside this repair.
