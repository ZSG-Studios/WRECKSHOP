# Verification

[Overview](README.md)

## 2027-01-01 — Windows offline scope

The scoped Git whitespace check passed. Each of the five case descriptors still names its original physical source, parent declaration and Rust filter. No compiler or test ran for this change. Current run identity and terminal results are Unknown.

After independent review and MAIN release, use the existing [launch-trial-rust suite](../../../tools/tests/suites/launch-trial-rust/suite.json) with these exact selectors or reuse a matching complete run that covers them.

- `launch-trial-rust/client-explicit-legs-bind-selected-version-and-segment-once`
- `launch-trial-rust/server-explicit-legs-bind-selected-version-and-segment-once`
- `launch-trial-rust/incompatible-client-explicit-legs-bind-selected-version-and-segment-once`
- `launch-trial-rust/client-unavailable-replay-keeps-actual-route`
- `launch-trial-rust/incompatible-client-unavailable-replay-keeps-actual-route`

Match each role and its source pins to the original case result. The registration filter is `shared::trial::application::tests::explicit_legs_bind_selected_version_and_segment_once` for both legs in each role. The replay filter is `shared::trial::gameplay_input::unavailable_replay_keeps_actual_route`. Require original sequence 2, retry 2 and original 3 in order, three unavailable pairs and false local accounting. Retain native exit and completed results for all five selectors.
