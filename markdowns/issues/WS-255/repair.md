# Repair

[Overview](README.md)

2027-01-01 record. Networking provides the receipt of the peer leave. Server uses it for classification while preserving separate expiry, replacement and stop outcomes.

## Source changes

Applied source in `game/server/authority/edges.rs` selects Clean from a genuinely matched peer leave. `game/server/authority/peer_timing.rs` at `742E7A90EDA3F6E4D41B464E46343FBE2B7E687FC867906D57098E12B6D6432C` retains receipt association. The case `game/server/authority/cases/edges/only_a_received_disconnect_retires_clean.rs` at `40C99B281E006C6C57634ED2945B62B86DD7DE6B7FA49FFA976BA9290A2089F7` proves positive expiry takes precedence over a cached leave. The exact original preimage for the classifier is Unknown.

Checked source SHA-256 at the 2027-01-01 documentation readback. These identify the files read, separately from historical verification inputs.

- `game/server/authority/edges.rs` · `2AE6C87E4B7339669611AB94103AF4FA8E66442DBF46E119B949FC47D700799B`

- `game/server/authority/peer_timing.rs` · `742E7A90EDA3F6E4D41B464E46343FBE2B7E687FC867906D57098E12B6D6432C`

- `game/server/authority/cases/edges/only_a_received_disconnect_retires_clean.rs` · `40C99B281E006C6C57634ED2945B62B86DD7DE6B7FA49FFA976BA9290A2089F7`
