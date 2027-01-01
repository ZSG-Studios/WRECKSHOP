# Repair

[Overview](README.md)

On 2026-12-31, Server strengthened four behavior cases: `adoption-completion-and-disposal-are-distinct`, `saturated-sink-preserves-result`, `canonical-observation-is-not-changed-by-projection`, and `ordinary-app-has-no-selected-display-resource`. The timing case kept its registered selector and gained a test-only tick with committed work still due. It verifies the invalid-duration refusal separately from the outstanding-work refusal.

## Applied source and pipeline updates

| Repo-relative path | Recorded SHA-256 prefix | Change |
| --- | --- | --- |
| `game/server/authority/cases/controls/adoption_completion_and_disposal_are_distinct.rs` | `6A01D669` | Assert separate adoption, completion and disposal outcomes. |
| `game/server/authority/cases/controls/saturated_sink_preserves_result.rs` | `82100928` | Check the retained result with a saturated sink. |
| `game/server/authority/cases/presentation/canonical_observation_is_not_changed_by_projection.rs` | `50930AE4` | Compare the canonical observation after projection. |
| `game/server/sessions/cases/presentation/ordinary_app_has_no_selected_display_resource.rs` | `EDC2C41A` | Assert the selected-display resource is absent in the ordinary app. |
| `game/server/live/cases/timing/rejects_origin_without_a_committed_tick.rs` | `DC85B6D6` → `7DE1E3C5` | Add the outstanding-tick arm under the existing selector. |
| `game/server/simulation/mod.rs` | `62CA241C` (review base) | Provide the test-only setup for a tick that still has work due. |
| `tools/pipeline/domains/backlog/rust_source.lua` | `62851D83` (save input) | Change the pinned guard text from `H11 requires a positive whole second` to `H11 start has debt`. |
| `tools/tests/suites/layout/cases/rust-test-inventory.lua` | `E0CF7DF4` (save input) | Apply the same text substitution in the inventory check. |

The revised timing case and its unchanged selector are joined to the closing result. Unknown: standalone final hashes for the simulation edit and the two Lua substitutions, and the preimages of the four initial tightened cases.
