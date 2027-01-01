# Repair

[Overview](README.md)

2027-01-01. Client traced the `frameControlRequested` field from the portable attempt to the native process observation and collection. The reader requires agreement on the attempt, capture and request before reading the selected images. The dependency-profile change requires matching rebuilt artifacts before claiming an improvement in frame cost.

## Source changes

The installed original-attempt binding is visible in [launch process](../../../tools/pipeline/domains/launch/process.lua) `191243F96C9FB338F024C62315B83BBC614C07A401D3E2C19E4315BC3AFCC04A`, [launch collection](../../../tools/pipeline/domains/launch/collection.lua) `9B178CBE428013AB4C3ADC805D048D70FDC66ED498AE6AF2F696AB1BFE9A9C63`, and [native frame collection](../../../tools/pipeline/domains/rendering/native/src/frames/collection.rs) `D43CC7D7E1F1C9808BBEB3EE5B1E91A679F3F4AB06010A818783BCEFC277BA8A`. The process records the requested flag, the launcher binds it to the attempt observation, and the native reader reconciles the independent request before using selected captures. These are checked current file identities. The exact earlier before-image for this flag change and the original dev-profile before/after hashes are Unknown. The source changes support attribution and preserve the original eligibility rules. The credited held-pair repair remains unproved.
