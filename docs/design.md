# WRECKSHOP design

WRECKSHOP is a multiplayer sandbox where creators build original games and communities choose how to play them. A game mode can combine addons from different creators to change its tools, rules, interface, or presentation.

## Game modes and addons

- Publish game modes and addons independently. Addons declare their dependencies, the interfaces they use, and the capabilities they request. A single addon can work with multiple modes that expose compatible interfaces.
- Choose a separate addon set for each mode. A player controls their local session. A community server operator controls the shared session. Save and share those choices as mode profiles so another host can reproduce the setup.
- Let mode authors recommend supported setups and explain compatibility. Allow hosts to try other combinations when the addon meets the required interfaces and session policy. Show conflicts and missing dependencies before launch.
- Treat permission as separate from compatibility. Grant an addon only the capabilities allowed for that session. The server controls shared gameplay effects, and approved shader assets use the host's validation path.

## Package layout

The [platform](../game) owns the catalog and selection of experiences,
game modes and addons. Its [addon host](../game/runtime/addon-host) reads
the embedded definitions. The [worker](../game/runtime/addon-worker) runs
the isolated checks with [native ABI types](../game/runtime/bindings).
Creator code uses the [SDK](../sdk) and stays independent of the platform's
Rust modules. Each [addon](../addons) is an independently testable
package. An [experience](../experiences) selects a mode and packages by ID.
For example, the [movement experience](../experiences/movement/experience.toml)
selects the [Rust implementation](../addons/rust/movement/addon.toml).

| Responsibility | Platform | Addon | Experience |
| --- | --- | --- | --- |
| Client | `game/client/` | `client/profile.toml` and optional `client/src/` | `client/profile.toml` |
| Shared | `game/shared/` | `shared/src/` and optional `shared/schemas/` | `shared/profile.toml` |
| Server | `game/server/` | `server/profile.toml` and optional `server/src/` | `server/profile.toml` |

Client code handles input, presentation and prediction. Shared code owns
contracts and deterministic rules. The server owns authoritative decisions.
All eleven examples select the same local shared source from both realm
profiles. Each worker check exercises the movement module once. Separate
client and server instances, permissions and live sessions still require
runtime integration.

Keep package content in `assets/` and `shaders/`, test inputs in
`tests/fixtures/` and expected results in `tests/expected/`. The
[current checks](wasm.md) recognize a fixed movement fixture format.
Full packages will also declare versioned dependencies, interfaces, requested
capabilities, resource limits and content. Keep session policy independent of
package requests.

## Engine and creator API

- Build the trusted host on Bevy, with Rapier for physics and Lightyear for multiplayer.
- Run game and addon code in isolated Wasmtime workers. Expose a versioned C ABI to Wasm guests and generate language bindings from a shared API definition.
- Expose selected Bevy capabilities through typed queries, validated commands, and bounded events. The host owns the live world, rendering, and server authority.
- Ship WESL shader assets alongside an addon's Wasm gameplay module. Addon code runs in Wasmtime and requests approved effects through the C ABI. Bevy compiles and runs shaders on the GPU after the host checks the declared stages and resource needs. The host controls GPU resource access.

## EGP-Wasm execution model

The [WRECKSHOP Wasm toolchain](wasm.md) adapts the EGP-Wasm movement example and ABI v2 to a Rust worker. All source required for the examples lives in this repository. The Bevy integration follows the same model.

- Give each addon instance a private Wasmtime store, memory, and grants. Share verified compiled code where supported. Keep package identity, permissions, and resource budgets in the trusted broker.
- Use one versioned C ABI for Rust, C, C++, Zig, Odin, C3, AssemblyScript, C#, Luau, JavaScript and TypeScript. Keep the language list in the [compiler catalog](../tools/addons/catalog.psd1). Run the interpreters and managed runtime inside their Wasm guests.
- Read authorized Bevy ECS snapshots and submit bounded command batches through opaque handles. Validate a whole batch before the host applies it at the appropriate point in Bevy's schedule. The server owns shared state and connects committed changes to Rapier and Lightyear.
- The worker checks movement replies, missing grants and invalid request fields. The next integration step is to route the same exchanges through the Bevy host, including stale handles, atomic batch rejection and recovery after a worker failure.
