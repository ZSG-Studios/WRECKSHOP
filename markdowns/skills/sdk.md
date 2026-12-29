# WRECKSHOP creator SDK

Apply the [repair batch rule](../../markdowns/team.md#repair-batch-rule) before any test. Examples do not grant execution authority.

Read the [project rules](../../AGENTS.md) and check the authorized stage before editing. Run commands from the repository root.

## Trace the creator's code

Use the [language index](../../sdk/languages/README.md) to select `rust`, `c`, `cpp`, `zig`, `odin`, `c3`, `assemblyscript`, `csharp` or `luau`. Read the package ID, shared source and realm profiles from `addon.toml`. Follow `tests/validation.toml` to its suite. Keep packages independently buildable.

For example, [movement-rust](../../addons/rust/movement/addon.toml) uses [on_tick](../../addons/rust/movement/shared/src/addon.rs) for the movement rule and [bridge.rs](../../addons/rust/movement/shared/src/bridge.rs) for the exchange. For C# inspect the managed bundle and Mono WASI adapter. For Luau inspect the bytecode and VM adapter. Check which payload the worker loaded when a change appears to have no effect.

Keep creator rules in the guest language. Put reusable typed helpers in `sdk/languages/`, runtime adapters in `sdk/runtimes/` and compiler selection in [the tooling catalog](../../tools/addons/catalog.psd1). Give creators named inputs, units and results. Keep buffer offsets and runtime setup inside the SDK for new starters.

## Decide whether an interface must change

Prefer an existing operation or a [guest gameplay contract](../../markdowns/plan/contracts.md). For a [missing platform primitive](../../markdowns/plan/creator-api.md#reviewing-a-missing-operation), document the Bevy gap and expected observations first. Follow the [ABI plan](../../markdowns/plan/abi.md) to define the operation once, generate all nine bindings and check host, worker and guest compatibility. Use `wreck_` public symbols and preserve retired IDs. Keep Bevy objects and native pointers private.

Preserve [movement v2](../../sdk/abi/abi.h), including both 48-byte little-endian records and signed `x_mm` in millimetres. Version SDK, ABI, packages, state and protocol independently. Reserve sensitive enforcement changes for Daybreak.

## Verify an existing fixture

During a [slow repair](../../markdowns/team.md#when-a-repair-is-taking-too-long), isolate the first failing language and layer. Check the changed binding or payload there first. Keep the required shared-contract matrix and actual host checks for integration.

Freeze expected cases before discovery. With populated caches, use `./tools/xmake.ps1 --offline check-addon movement-rust` for that package. For another registered package use its manifest ID. A folder path is rejected by the selector: `addons/rust/movement` must report `unknown addon addons/rust/movement` without launching a build or worker. Use `./tools/xmake.ps1 --offline check` for shared changes affecting all nine. See [setup and selection](../../markdowns/wasm.md) for first runs. Record revision, changed inputs, loaded payload and each language's result. Separate worker evidence from live host, multiplayer and installed SDK claims.

## Verify a creator starter

After Stage 1 completion and authorized resumption, [SDK foundation](../../markdowns/plan/sdk-tests.md#sdk-foundation) requires nine separate editable starters before Stage 2 features. Use the starter's own documented Xmake entry point. If it is absent, report that gap. The fixture command above only checks the original package. Preserve that reference, build the starter separately and match the edited source and built payload to the actual worker load. Check the worker reply independently using these plan expectations.

| Initial steps and hits | Contact | Expected steps and hits |
| --- | --- | --- |
| 4 and 1 | yes | 5 and 2 |
| 4 and 1 | no | 5 and 1 |

Include a negative control alongside both correct cases in the released batch.
In a disposable starter copy under `.data/`, omit the hit increment.
For contact, expect five steps and only one hit. Preserve the result.
An unrelated failure cannot satisfy the control. Have a reviewer unfamiliar
with the starter follow the documented build path. Keep missing cases open.
