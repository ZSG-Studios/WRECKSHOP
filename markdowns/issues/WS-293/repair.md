# Repair

[Overview](README.md)

## 2027-01-01 — Applied test changes

Base commit `eb71d7399093866ad031a41db1519c8a158bf0cc`. The following Git blob prefixes identify the original and working-tree bytes under [game/shared/trial](../../../game/shared/trial/).

| File | Before | After |
|---|---|---|
| [application.rs](../../../game/shared/trial/application.rs) | 13c8b7fc | 556e92d3 |
| cases/application/explicit_legs_bind_selected_version_and_segment_once.rs | f96855b0 | 78beaabf |
| cases/application/server/explicit_legs_bind_selected_version_and_segment_once.rs | f96855b0 | 78beaabf |
| cases/application/incompatible-client/explicit_legs_bind_selected_version_and_segment_once.rs | ed44e696 | 385c1759 |
| [gameplay_input.rs](../../../game/shared/trial/gameplay_input.rs) | 383915ce | e87dba50 |
| cases/gameplay_input/unavailable_replay_keeps_actual_route.rs | 077c9860 | c65c822b |
| cases/gameplay_input/incompatible-client/unavailable_replay_keeps_actual_route.rs | 077c9860 | c65c822b |

Replaced the setup-only helper `app_with_trial` with `assert_trial_registration(expected_schema: u32)`. Each leg starts with a fresh app and no selected trial. Registration at tick 1000 succeeds. A second registration at 2000 must return the existing duplicate error without changing the selected schema, leg or tick. Each leaf passes a literal schema so the expectation remains independent of the implementation constant.

Replaced `observe_unavailable_replay` with `assert_unavailable_replay_route()`. It owns a fresh zero-capacity source, submits both authored events and checks the same ordered observations and loss counters. Both client leaves call it. Existing test-only inclusion conditions and module boundaries remain intact. No carrier, suite descriptor or dispatcher edits were needed.
