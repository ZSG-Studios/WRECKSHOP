# WRECKSHOP design

WRECKSHOP is a multiplayer game platform where creators build original experiences and communities choose how to play them. A game mode can combine addons from different creators to change its tools, rules, interface or presentation.

See the [engine and platform plan](plan/README.md) for delivery order,
[source audit](plan/audit.md) for the current implementation and
[acceptance register](plan/acceptance.md) for the required proofs.

## Core game and Sandbox

The **core game** in [game/](../game) implements the general tools that give
addons their capabilities. **Sandbox** is a separately installable experience
planned for `experiences/sandbox/`. Build it like a creator addon, using public
interfaces, its own profiles, assets, tests and selectable dependencies. The
core must start and load other experiences with Sandbox completely absent.

| Concern | Core game and public SDK | Sandbox or another creator package |
| --- | --- | --- |
| Building | Pick an object, query a surface, validate a transform, create a joint and undo an accepted edit | Choose a weld tool, show a preview, choose snapping defaults and bind a shortcut |
| Player | Supply input actions, camera controls, physics, ownership and replicated state | Choose movement rules, spawn locations, equipment and camera behavior |
| Interface | Expose Bevy UI widgets, bindings, focus and accessibility | Assemble a spawn menu, HUD and tool palette |
| Content | Load approved assets and scenes, resolve packages, run guests and save versioned state | Supply maps, props, blueprints, rules, presets and dependencies |

For example, the core implements the operation to connect two bodies. A tool
addon decides how a player picks the anchors. Sandbox selects that tool and
its defaults. A vehicle experience can reuse the same operation and supply a
different interaction. Neither experience needs a private engine hook.

The [native Rust platform loader](plan/core.md#wasm-gameplay-boundary) is
the sole integration between gameplay and Bevy or its libraries. All
executable experience, game mode and addon logic runs as Wasm guests.
Sandbox and every other first-party project use the same versioned public
C ABI as community projects. Only data, assets and WESL travel outside Wasm.
None can supply gameplay logic.

If the hinge tool needs a missing capability, add the reusable operation
to the platform and expose it through the public ABI. Test it in another
experience. Keep the tool's interaction rules in its Wasm guest.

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

| Responsibility | Platform | Addon | Experience or mode |
| --- | --- | --- | --- |
| Client | `game/client/` | `client/profile.toml` and optional `client/src/` | `client/profile.toml` and optional `client/src/` |
| Shared | `game/shared/` | `shared/src/` and optional `shared/schemas/` | `shared/profile.toml` and optional `shared/src/` |
| Server | `game/server/` | `server/profile.toml` and optional `server/src/` | `server/profile.toml` and optional `server/src/` |

Client code handles input, presentation and prediction. Shared code owns
contracts and deterministic rules. The server owns authoritative decisions.
All nine examples select the same local shared source from both realm
profiles. Each worker check exercises the movement module once. Separate
client and server instances, permissions and live sessions still require
runtime integration.

**Package IDs.** Name an addon `<type>-<language>`, using its folder's type
and [catalog](../tools/pipeline/domains/build/catalog.json) language ID. For example,
`addons/rust/movement/` is `movement-rust` and a planned `addons/cpp/hinge-tool/`
would be `hinge-tool-cpp`. Use the folder name as an experience's ID. Write
both in lowercase with single hyphens and keep an ID unique across every
package kind. The manifest is authoritative. Read the type and language from
the package path and manifest, and never split the ID to recover them.
Keep a published ID after a rename or move.

**Package folders.** [D-11](plan/decisions.md) sets one home for each kind.
Add `content/` and `editor-tools/` with their first real package.

| Kind | Source folder | ID |
| --- | --- | --- |
| Addon | `addons/<language>/<type>/` | `<type>-<language>` |
| Experience or game mode | `experiences/<id>/` | Folder name |
| Content-only pack | `content/<id>/` | Folder name |
| Editor tool | `editor-tools/<language>/<type>/` | `<type>-<language>` |

- A mode shared by several experiences is its own package in `experiences/`,
  with its own version, tests and manifest kind. Other experiences select it by
  ID and version and never copy its source. Its manifest names the guest language.
- A content pack holds data, assets or WESL. It has no language, guest entry
  or Wasm stub. Never invent a language to fit it under `addons/`.
- An editor tool declares its Wasm entry in `editor/profile.toml`. It has no
  client or server profile, and no game package depends on it.

Keep package content in `assets/` and `shaders/`, test inputs in
`tests/fixtures/` and expected results in `tests/expected/`. The
[current checks](wasm.md) recognize a fixed movement fixture format.
Today's manifests select addons by bare ID and carry no format version.
The planned [package schema](plan/packages.md#one-package-model) adds both a
format version and exact addon versions. Migrate the checked-in manifests with
it. Full packages will also declare versioned dependencies, interfaces, requested
capabilities, resource limits and content. Keep session policy independent of
package requests.

The [blank experience](../experiences/blank/experience.toml) uses the same
layout with no mode or addons. Its [startup check](plan/results/CORE-00.md)
exercises the guest-free lifecycle.

## Engine and creator API

- Build the trusted host on Bevy, with Rapier for physics and Lightyear for multiplayer.
- Use [FastNoise2 with FastSIMD](plan/core.md#terrain-and-procedural-textures) for terrain and procedural textures, [sherpa-onnx](plan/packages.md#offline-speech) for offline recognition and synthesis and [DuckDB](plan/packages.md#one-database-engine) for all local, analytical and hosted database roles.
- Use [Landmass and Rerecast](plan/runtime.md#character-navigation) through the existing Bevy plugins. Supply 2D navigation geometry independently of the 3D bake. Check multi-level paths, avoidance and actual Rapier movement separately.
- Qualify [Glaze for typed platform data](plan/core.md#platform-data) through a private adapter. Keep Serde/TOML for current manifests until migration checks pass. Bevy owns world serialization. Persistence owns durable transactions.
- Keep game UI in Bevy. Build the [standalone Rust editor](plan/editor.md) as one Bevy application. Compose Feathers widgets in Bevy UI and use Bevy cameras, picking and input for the viewport. Keep editor features out of game and server builds. Use Bevy/wgpu Vulkan on Windows and Linux and Metal on Apple silicon macOS. Launch the client, editor and headless dedicated server on Windows and Linux. Apple silicon macOS gets all three afterward. Android and iOS game clients also follow with [full addon parity](plan/acceptance.md#mobile-client-parity).
- Follow [module ownership](plan/bindings.md#module-ownership). Verify library bindings, then give each feature one independently removable Rust owner. Prove its single implementation through an existing Bevy plugin or a thin adapter before exposing gameplay operations through the public Wasm C ABI. Pure tooling functions need no Bevy plugin.
- Generate SDK bindings from a shared API definition and keep Rust layouts private.
- Expose selected Bevy capabilities through typed queries, validated commands, and bounded events. The host owns the live world, rendering, and server authority.
- Keep WESL in the owning package's `shaders/` directory. Ship it alongside Wasm gameplay or in a source-only pack with no guest language or stub. A scripted game can select a separate pack through its ordinary profile and request its public effect through the C ABI. The standard loader resolves the pack in preview and installed play. Bevy compiles and runs the shader after the host checks the declared stages and resource needs. See the [package model](plan/packages.md#one-package-model), [SDK shader guidance](../sdk/shaders/README.md) and [S4 checks](plan/acceptance.md#graphics).

## EGP-Wasm execution model

The [WRECKSHOP Wasm toolchain](wasm.md) adapts the EGP-Wasm movement example to a Rust worker. All source required for the examples lives in this repository. Keep the movement ABI v2 records and behavior for the first live Bevy integration. Its exports use the [`wreck_` prefix](plan/abi.md#symbol-names). Meet the [EGP-Wasm lessons](plan/runtime.md#lessons-carried-from-egp-wasm) in idiomatic Rust.

- Run guests only in isolated Wasmtime workers. Give each addon instance a private Wasmtime store, memory, and grants. Share verified compiled code where supported. Keep package identity, permissions, and resource budgets in the trusted broker.
- Use one versioned C ABI for Rust, C, C++, Zig, Odin, C3, AssemblyScript, C# and Luau. Keep the language list in the [compiler catalog](../tools/pipeline/domains/build/catalog.json). Run the interpreters and managed runtime inside their Wasm guests.
- Read authorized Bevy ECS snapshots and submit bounded command batches through opaque handles. Validate a whole batch before the host applies it at the appropriate point in Bevy's schedule. The server owns shared state and connects committed changes to Rapier and Lightyear.
- The worker checks movement replies, missing grants and invalid request fields. The next integration step is to route the same exchanges through the Bevy host, including stale handles, atomic batch rejection and recovery after a worker failure.
