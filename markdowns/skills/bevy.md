# WRECKSHOP Bevy implementation

Apply the [repair batch rule](../../markdowns/team.md#repair-batch-rule) before any test. Examples do not grant execution authority.

## Locate the owner

Trace the selected role from [game startup](../../game/main.rs) or [editor](../../editor/README.md) to the plugin registration and schedule. Check feature gates and pinned APIs before changing dependencies. Follow [module ownership](../../markdowns/plan/bindings.md#module-ownership). Prefer a removable feature module with a small registration function.

Keep camera, input and rendering on the client. Keep shared simulation usable headlessly and authoritative decisions on the server. Native Rust connects Bevy to platform services. Executable experience, addon and creator tool logic belongs in isolated Wasm guests using the [public ABI](../../markdowns/plan/abi.md). Keep Bevy types inside the platform.

## Wire and diagnose a system

1. Identify the producer, data lifetime and consumer. Register resources and messages in the owning plugin. Check that the role installs it exactly once.
2. Choose the schedule by when the result must be visible. Follow the [authoritative tick](../../markdowns/plan/runtime.md#one-authoritative-tick) for simulation. A rendered frame may span zero or multiple fixed steps. Keep presentation interpolation separate.
3. Order dependent systems within the same schedule using existing sets or a short chain. Leave independent systems parallel. For missing updates, check run conditions, query matches, message timing and when deferred commands become visible. Observe the first point where expected and actual state diverge.
4. Across app or schedule boundaries, trace the extracted sample or message explicitly. Check its frame, tick or epoch identity at the consumer. A renderer completion marker alone does not prove a neighboring app sample exists or that GPU readback finished; require the observation named by the contract.

## Example check for delayed zoom

This is a proposed regression check. The source trace alone cannot establish runtime behavior.

Trace [client setup](../../game/client/mod.rs) into [play installation](../../game/client/play/mod.rs). In Update, `ClientPresentation` chains input collection before dispatch. [Dispatch](../../game/client/play/input.rs) adds the zoom delta to `ViewState.camera_distance` and clamps it to 3–30. [Rendering](../../game/client/rendering/mod.rs) schedules [lane update](../../game/client/rendering/lane.rs) after that set.

With input enabled and no leave in progress, start at 12 and deliver one accepted +2 zoom action. Expect 14 at dispatch and at the lane read in the same update. A second update without input should stay at 14. If both reads agree, inspect the camera transform and rendered frame before changing input order.

## Verify the affected path

For a [stalled repair](../../markdowns/team.md#when-a-repair-is-taking-too-long), isolate the first divergent tick or frame in the owning schedule. Prove the change there while preparing any required live capture against the same inputs.

Use the [workspace launcher](../../README.md#windows-x64) for authorized checks. For headless registration, follow `physics_and_network_plugins_update_without_a_window_or_connection` in [game/main.rs](../../game/main.rs). It installs the real simulation, finishes and cleans up plugins, updates twice and counts one default Rapier context per dimension. In an isolated test fixture, omit the relevant registration and require the expected observation to fail. Keep live registration and frozen inputs unchanged. For visible changes also exercise the actual client and verify the frame independently. Report which layers ran and any gaps.
