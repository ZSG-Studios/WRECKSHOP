# Repair

[Overview](README.md)

The 2026-12-29 follow-up separated connection cleanup from later local shutdown and flag restoration. Daybreak owned provider observations, and MAIN owned the public failure report. MAIN retained the first failure and made reported phases distinguish completion, failure and retained work. A later release-path correction reduced repeated input comparisons.

## Source changes

The reviewed public-safe source references are [tools/pipeline/domains/daybreak/connection.lua](../../../tools/pipeline/domains/daybreak/connection.lua), historical identity `829309B5`, and [tools/tests/suites/launch-entry/cases/private-helper-release-stages.lua](../../../tools/tests/suites/launch-entry/cases/private-helper-release-stages.lua). The later public checkpoint `dca92ed003215a5b0d636b6ec38d0a2bb7827043` contains blobs `dcdcd6ccf7488c0b8900f6d569a0662da4ca2db4` and `59b56f9594fa515a147ed50b688ed1f9742c4bbc` at those paths. These checkpoint blobs are source locators, not substitutes for the historical evidence identities. The reporting correction was applied for the recorded controls. The exact public preimage of the historical correction is unknown.
