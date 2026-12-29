# Rust bindings and Bevy integration

[Library decisions](libraries.md) · [Game architecture](core.md) · [Navigation contract](runtime.md#character-navigation) · [Acceptance](acceptance.md)

**Planning review, 27 December 2026.** Follow the selected library’s upstream
guide for the exact version being integrated. Recheck releases, features and
examples when changing a pin. The versioned guide references below record
what was reviewed. Only the integrations identified as present have been
found in this workspace. A published plugin alone establishes no local test result.

A Rust binding calls a native library. A Bevy plugin sets up ECS resources,
systems and schedules. Use an existing plugin where it owns that integration.
Keep document, storage and codec logic callable by tools without starting a
Bevy app. Use one native build per dependency and target under the
[native integration procedure](libraries.md#native-integration).

## Module ownership

Use the [creator task map](creator-api.md) to trace a gameplay request to
its owner, guest contract and release check. For [unmapped operations](creator-api.md#reviewing-a-missing-operation),
record the consumer and evidence before expanding the SDK.

Start with Bevy's existing facilities, then a focused Rust implementation.
Give each feature one owner and a small Rust interface. For a selected
non-Rust dependency, keep the binding and any necessary shim inside that
owner. Use the same provider in all consumers of the same operation.

**Before publishing a gameplay operation**, call its Rust implementation
from a Bevy app for the relevant role. Prove the actual result, schedule,
failure and shutdown behavior. Only then expose it through the
[public Wasm C ABI](abi.md). Keep a vendor's private C interface separate
from that contract. Built-in cookers need no gameplay API.

**Authoring operations** use the [same public Wasm ABI](abi.md#authoring-and-gameplay-operations).
The standalone Rust editor uses the project's pinned Bevy for its window,
input, focus, UI and viewport. Its native interface maps panel descriptions to
[Feathers widgets](../../engine/bevy/crates/bevy_feathers/src/lib.rs) and routes
each action to one owner. Keep the widget adapter in the editor target.
The native core owns project loading, documents, undo and save, extension
discovery and lifecycle, the standard Play handoff, Bevy integrations and
[diagnostic collection](diagnostics.md).
Optional analysis and editor UI use typed authoring operations. Most
non-basic first-party tools are separately toggleable Wasm extensions using
the same public surface as community tools. Document any native exception by
the core responsibility it serves. Route [tool requests](creator-api.md#develop-and-inspect-a-project)
through the same owning services and document transactions. A pure document
operation needs no Bevy plugin.

| Feature | How the host integrates it | What the guest can request when supported |
| --- | --- | --- |
| Input, game UI, scenes and rendering | Reuse Bevy's systems, asset loaders and renderer. The editor draws its own scene viewport alongside Bevy UI. Keep player UI independent of the editor layout and plugins. | Named actions, UI descriptions, scene operations and approved material parameters. |
| Physics and navigation | Register Rapier and the [Landmass and Rerecast plugins](#navigation-with-community-bevy-plugins) in the owning world. One system feeds intended motion into physics. | A joint query, route goal or movement intent. Collision resolution stays in the host. |
| Multiplayer | Use Lightyear and its Replicon backend once per role. Keep session and replication policy in the platform. | Public messages, entity references and observed results. |
| Desktop Steam | The optional client plugin owns initialization and callbacks. Keep local play independent. | Only documented platform operations. No SDK handle or mandatory Steam startup. |
| [Glaze](#glaze) | A Rust document service wraps the C++ adapter. Call it directly from tools. Give any runtime operation a narrow Bevy caller. | Typed document operations where needed. No native parser objects. |
| [Terrain and procedural textures](#fastnoise2-and-fastsimd) | One Rust sampler feeds Bevy tasks and authoring tools. Share graph and seed handling. | A versioned recipe, region request and job result. |
| [DuckDB](#duckdb) | One Rust store service handles local and hosted roles. A Bevy resource queues requests and receives results. | Domain operations such as saving a checkpoint. No SQL connection or raw query surface. |
| [Speech and voice](#speech-and-voice) | Client services own recognition, synthesis and codec state. Small Bevy systems route actions, results and audio. | Supported speech requests, status and channel controls. No inference or device handles. |
| Wasmtime and language runtimes | The host supervises the Rust worker. Guest adapters stay inside Wasm. | The SDK exchange itself. No second scripting or plugin loader. |
| Editor extensions | The editor hosts first-party and community Wasm tools. The core owns document state and retires each tool's contributions when disabled. | Register commands, panels and gizmos, inspect typed records and propose edits while enabled in the editor. |
| Construction, session, settings and localization | Platform Rust services own these rules' primitives over Bevy, Rapier, Lightyear and the settings store. See the [creator task map](creator-api.md). | Bounded edits, roster and rights reads, effective settings and translated text. No raw entities, connections or player files. |
| Asset cookers, Git and compilers | Own the underlying services outside the player dependency graph. Optional editor tools use public authoring operations to access them. | An authoring guest can propose an import recipe. The stock importer produces ordinary project assets. Gameplay consumes packaged artifacts. |

### Adding or removing a feature

After the [SDK foundation](sdk-tests.md#sdk-foundation), start each public
feature with the smallest example a creator would write and the effect a
player should observe. Check the example in each supported language before
freezing its public shape. Keep encoding, version checks and host calls in
the binding. Preserve the example as an executable regression case when
the operation lands. Use the [usability checks](sdk-tests.md#creator-usability)
to review changes to existing APIs as well.

1. Put the feature in its existing client, shared or server area. Keep
   implementation, native dependency selection, settings, lifecycle, tests
   and Bevy registration together. Use a module by default and a separate
   crate when dependency or build isolation warrants it. Startup composes
   role-specific features. It contains no package-specific decisions.
2. Depend on the feature's narrow Rust interface. Use an existing Bevy plugin
   for ECS or scheduling integration. For a service, register only the resource
   and systems needed to call it. Keep pure code usable without Bevy. Do not
   reimplement the service in the editor, worker or each language binding.
3. Inspect the resolved Cargo features, native link inputs and packaged files
   for each target. Compare the graph with the feature enabled and omitted.
   Explain duplicate versions and remove redundant providers, double builds,
   repeated plugin registrations and extra callback loops. After changing
   the role or features, compare the incremental output with a clean build
   and reject stale files. A comparison
   library must stay outside the shipped graph. Keep shared transitive
   dependencies that another feature still uses.
4. On shutdown, stop submissions, drain or cancel work, release resources
   and unregister subscriptions. Rebuild without the feature and confirm
   unrelated modules still run. A required missing operation stops the
   affected package with a diagnostic. An optional one reports unavailable.
   Restore the feature and rerun the same guest without recompiling it.
   Keep stable operation IDs and saved data across the change.

**Retiring an implementation.** Before deleting it, find every caller in source,
generated code, build flags, settings, docs and installed files, and give each
a working replacement or a recorded reason. Test an upgrade from a real older
install. Remove only files the installer owns, keep authored content and prove
the old code cannot load again. Keep a restore point. R6 records the result.

Use a feature-disabled test profile to exercise removal of a required release
feature. That build cannot qualify a product which promises the feature.
These checks concern build composition and clean session teardown. They do
not require unloading native code from a running process.

## Existing integrations

| Library | Current route | Bevy ownership |
| --- | --- | --- |
| Steamworks SDK | [bevy-steamworks 0.17.0](../../engine/bevy_steamworks/Cargo.toml) with the [local Bevy patch](../upstreams.md#steamworks-compatibility), `steamworks` 0.13.1 and `steamworks-sys` 0.13.0 in the [lockfile](../../Cargo.lock). | Keep the optional [client plugin](../../game/client/mod.rs) before rendering. It exposes the client resource and pumps callbacks in `First`. Do not add a second callback loop. A packaged native redistributable and a live Steam session require separate evidence. |
| Wasmtime | The [isolated worker](../../game/runtime/addon-worker/Cargo.toml) uses the Rust API directly. | The game communicates through the addon host. Keep runtime internals outside Bevy components. |
| .NET Mono, Luau | The [language adapters](../../sdk/languages/README.md) run inside guest Wasm. | No native Bevy scripting plugin or host CLR. Preserve the guest ABI and independent package and realm state. |
| C/C++, Zig and other guest compilers | [SDK tooling](../wasm.md) supplies compilers and guest adapters. | Compiler orchestration belongs to tooling. Compiling a guest does not require a native binding in the player. |

### Physics features

Turn off the default features of both Rapier bindings and name them per
[role](runtime.md#before-the-first-session). Their defaults enable
`async-collider`, `debug-render`, `picking-backend` and `to-bevy-mesh`, which
pull in Bevy rendering.

- **Server.** Enable none of those four. Supply cooked collider shapes, since
  building colliders from mesh assets at runtime needs `async-collider`.
- **Client and editor.** Add picking or debug drawing only where used.
- **Snapshots and determinism.** `serde-serialize` and `enhanced-determinism`
  are not enabled today. Follow the [snapshot and determinism trials](runtime.md#correction-and-reconnect-checks)
  before R4 and N3 close, then record the chosen features here for every role.

Engine owns the feature selection.

## Glaze

No maintained Rust binding covering Stephen Berry’s [Glaze](https://github.com/stephenberry/glaze)
or compatible Bevy plugin was identified in this review. Plan a small C++23
adapter around the header-only library. Xmake pins the headers and builds
one native artifact. A private Rust crate links it and exposes typed
operations to the CLI, editor, player and server. Keep exceptions, templates
and allocator ownership inside C++. Use a narrow versioned C interface with
explicit result and error ownership. No dedicated Bevy plugin is required.

Verify [JSON Pointer](https://github.com/stephenberry/glaze/blob/main/docs/json-pointer-syntax.md),
[JSON Patch](https://stephenberry.github.io/glaze/json-patch/),
[Merge Patch](https://stephenberry.github.io/glaze/json-merge-patch/),
[JSONB](https://stephenberry.github.io/glaze/jsonb/) and
[BEVE](https://stephenberry.github.io/glaze/binary/) against the
[document cases](libraries.md#glaze-and-world-data). The upstream
[JMESPath guide](https://stephenberry.github.io/glaze/JMESPath/) describes
partial reads. Compare the expressions used by the existing fixtures individually.

## FastNoise2 and FastSIMD

Use the [FastNoise2 C API](https://github.com/Auburn/FastNoise2/blob/v1.1.1/include/FastNoise/FastNoise_C.h)
from a Rust terrain service. [fastnoise2 0.4.0](https://docs.rs/fastnoise2/0.4.0/fastnoise2/struct.SafeNode.html)
and [fastnoise2-sys 0.2.0](https://docs.rs/fastnoise2-sys/0.2.0/fastnoise2_sys/)
are bindings for the original library. Verify compatibility before adopting the
wrapper. Its [published SIMD query](https://docs.rs/fastnoise2-sys/latest/fastnoise2_sys/fn.fnGetSIMDLevel.html)
uses `fnGetSIMDLevel`. The reviewed 1.1.1 header uses `fnGetActiveFeatureSet`.
Compare signatures and exported names for every call. Generate bindings from
the chosen header if the published ones differ.

- **Build.** Have Xmake drive the [upstream native build](https://github.com/Auburn/FastNoise2/wiki/Compiling-FastNoise2).
  Pin FastSIMD with the [matching FastNoise2 revision](https://github.com/Auburn/FastNoise2/blob/v1.1.1/src/CMakeLists.txt).
  Supply the local source through `CPM_FastSIMD_SOURCE`. If using the sys
  crate's linked mode, set `FASTNOISE2_LIB_DIR` and leave `build-from-source`
  off. Verify the selected archive, C++ runtime and FastSIMD linkage.
- **Bevy.** No compatible dedicated plugin was verified. Keep validated graph
  recipes in a resource and schedule grid batches on Bevy tasks. Check the
  requested cell and generation before applying completed buffers. Use shared
  world coordinates to avoid seams. Keep the node editor and
  [metadata serializer](https://github.com/Auburn/FastNoise2/blob/v1.1.1/include/FastNoise/Metadata.h)
  in the authoring path. Loading an encoded tree alone cannot prove editable
  round trips.
- **Acceptance.** Cover point queries and grid generation, 2D tiling, graph
  loading and handle release. Compare the active CPU paths on identical seeds
  and check the [terrain requirements](libraries.md#terrain-and-procedural-textures).

**Reproducibility.** Record the [native floating-point options](https://github.com/Auburn/FastNoise2/blob/v1.1.1/CMakeLists.txt),
including `FASTNOISE2_STRICT_FP` at the reviewed version, CPU features,
compiler and active dispatch. Compare strict and relaxed profiles separately.
The authoritative cooked terrain and collision data define the shared world.
Allow local regeneration only when its gameplay output matches the canonical
artifact. Otherwise deliver the cooked data. Bound visual-only differences
with predeclared tolerances. Pin physics features independently. The
[Rapier feature check](../../engine/rapier/src/lib.rs#L19) rejects `simd8`
together with `enhanced-determinism`. Compare valid configurations on the
same restore and network correction traces.

## DuckDB

Use [DuckDB's Rust client](https://duckdb.org/docs/current/clients/rust/overview).
The reviewed [duckdb 1.20001.0](https://docs.rs/crate/duckdb/1.20001.0)
targets DuckDB 2.0.1 with a matching `libduckdb-sys`. Check both versions
together at adoption and follow the [database rules](packages.md#one-database-engine)
before any engine upgrade. No compatible dedicated Bevy plugin was verified.
Run the [Windows link check](libraries.md#windows-link-checks) first.

- **Desktop build candidate.** Xmake runs Cargo. The `bundled` feature lets
  `libduckdb-sys` compile the native source once. If a target needs an
  external build, disable bundling and point `DUCKDB_LIB_DIR` and
  `DUCKDB_INCLUDE_DIR` to matching Xmake outputs. Follow the
  [maintainer build guide](https://github.com/duckdb/duckdb-rs/blob/main/README.md#notes-on-building-duckdb-and-libduckdb-sys)
  and [linked build script](https://docs.rs/crate/libduckdb-sys/latest/source/build_linked.rs).
- **Runtime.** A worker thread owns each synchronous
  [connection](https://docs.rs/duckdb/latest/duckdb/struct.Connection.html).
  A connection can move between threads but cannot be shared concurrently.
  For hosted concurrency use separate connections inside the process owning
  the writable file. Place bounded request and completion channels in a
  Bevy resource. Drain completions at a defined tick boundary. Keep conflict
  retries, commits, checkpoints and large scans off the simulation thread.
  Use the same service without Bevy for offline tooling and hosted APIs.
- **Acceptance.** Exercise [all database roles](packages.md#one-database-engine).
  Prove native Rust linkage, offline installation, recovery and concurrent
  transactions. Test [Android builds](https://duckdb.org/docs/current/dev/building/android)
  and iOS separately. An [Apple binding](https://github.com/duckdb/duckdb-swift)
  does not establish that the Rust client is deployable on iOS.

## Speech and voice

### Recognition and text-to-speech

Use the [official sherpa-onnx Rust examples](https://github.com/k2-fsa/sherpa-onnx/tree/master/rust-api-examples)
and the upstream C API they wrap. No compatible sherpa-backed Bevy plugin
was verified. The [bevy_tts](https://github.com/lightsoutgames/bevy_tts)
backend differs from the selected engine.

1. Use Cargo for the official `sherpa-onnx` crate. Have Xmake build the matched
   native libraries from pinned source. Set `SHERPA_ONNX_LIB_DIR`
   per the [linking guide](https://github.com/k2-fsa/sherpa-onnx/blob/master/rust-api-examples/for-advanced-users.md)
   to that output. Let sherpa own the
   [CPU ONNX Runtime](https://onnxruntime.ai/docs/build/inferencing.html#cpu)
   integration. Avoid linking another inference runtime. Its build script
   downloads libraries when that variable is unset, so fail the build if it
   is missing. Complete the [Windows link check](libraries.md#windows-link-checks) first.
2. Expose a client service to Bevy through request and result channels.
   Keep inference on a background thread. Use `OnlineRecognizer` for
   partial and final streaming results, `OfflineRecognizer` for batch input
   and [OfflineTts](https://docs.rs/sherpa-onnx/latest/sherpa_onnx/struct.OfflineTts.html)
   for synthesis. Stream PCM to the audio path and support stop and cancel.
3. Verify separate English recognition and synthesis packs, tokens and text
   processing assets. Test missing packs and first playable audio, including
   offline use and device changes. Follow the [speech acceptance criteria](packages.md#offline-speech).

### Opus voice chat

Use a Rust client audio service for capture, codec state and playback. Reuse
the [Bevy audio stack](../../engine/bevy/crates/bevy_audio/Cargo.toml)
and evaluate [CPAL](https://github.com/RustAudio/cpal) for capture. Keep
voice transport in the multiplayer layer. Avoid file or network work and
blocking waits on the audio callback.

| Binding route | Native ownership |
| --- | --- |
| [opus](https://docs.rs/opus/latest/opus/struct.Encoder.html) | The reviewed [0.4 manifest](https://docs.rs/crate/opus/latest/source/Cargo.toml.orig) brings a bundled libopus build through `opusic-sys`. Let Cargo own that copy if selected. |
| [opusic-c](https://docs.rs/crate/opusic-c/latest/features) | If Xmake owns libopus, disable default features and set `OPUS_LIB_DIR` to its output per [opusic-sys](https://github.com/DoumanAsh/opusic-sys). Verify the actual linked version. |

Choose one route per target. [bevy_voice_chat 0.3.0](https://docs.rs/crate/bevy_voice_chat/0.3.0)
targets an earlier Bevy and CPAL pair and uses a different optional codec.
[bevy_opus_audio](https://docs.rs/bevy-opus-audio/latest/bevy_opus_audio/)
decodes Ogg Opus assets. Neither is a verified live voice path for this
checkout. Test packet loss, malformed and missing frames, reset, cancellation, mute,
device switching, latency and spatial routing independently of speech inference.

## Navigation with community Bevy plugins

These are the plugin authors' integration guides. Landmass, Rerecast
and the bridge are community projects outside the Bevy engine tree.

### Version and dependency check

| Reviewed guide | Features for the first compatibility check |
| --- | --- |
| [bevy_landmass 0.13.0](https://docs.rs/bevy_landmass/0.13.0/bevy_landmass/) | Start with defaults disabled for the minimal examples. Review [mesh utilities](https://docs.rs/crate/bevy_landmass/0.13.0/features) when the 2D input needs them. |
| [bevy_rerecast 0.6.1](https://docs.rs/bevy_rerecast/0.6.1/bevy_rerecast/) | Start with defaults disabled and `bevy_mesh` enabled. Keep optional [debug and editor features](https://docs.rs/crate/bevy_rerecast/0.6.1/features) out of the headless path. |
| [landmass_rerecast 0.4.0](https://docs.rs/landmass_rerecast/0.4.0/landmass_rerecast/) | Use the published 3D bridge and its [integration example](https://docs.rs/crate/landmass_rerecast/0.4.0). The mesh backend does not require Avian. |

The target family is Bevy 0.20. The [workspace redirects](../../Cargo.toml)
use a local development tree with compatibility patches. Inspect the resolved
graph for Bevy app, ECS, asset, mesh, math, transform and gizmo types. Some
local crates retain `0.20.0-dev` versions. Do not assume a registry dependency
will unify with them. The engine math path uses `glam` 0.33.12. Check the
[Landmass core](https://docs.rs/crate/landmass/0.9.4) and
[Rerecast core](https://docs.rs/crate/bevy_rerecast_core/0.6.1) vector conversions.
Reject duplicate incompatible Bevy types at a shared boundary. Record the
resolved versions, features and target in the integration evidence.

**Make the plugins use the local Bevy.** The reviewed plugins ask for `^0.20`
of `bevy_asset`, `bevy_camera`, `bevy_gizmos`, `bevy_light`, `bevy_mesh` and
`bevy_tasks`, among others. The local copies of these six are `0.20.0-dev`,
which that range excludes, and the root manifest does not redirect them. Cargo
would add registry copies whose types do not match ours. Engine completes this
before the navigation part of R2.

1. Resolve the plugins in a disposable copy with the chosen features. List every
   `bevy_*` package that comes from the registry and also exists under
   `engine/bevy/crates/`. Optional features can add crates such as
   `bevy_material`, `bevy_pbr` or `bevy_render`.
2. For each one, set the local crate version to `0.20.1+wreckshop` and add its
   path to `[patch.crates-io]` in the root manifest. Extend the version row in
   [Local patches](../upstreams.md#local-patches) in the same change.
3. Resolve again and repeat until no such duplicate remains. Unrelated registry
   plugins may stay. Fail the check on any duplicate or unused redirect.
4. Compile the WRECKSHOP integration that passes one `Handle<Mesh>`, transform
   and gizmo type between our code and each plugin. Verify the
   [affected WRECKSHOP behavior](delivery.md#dependency-validation) through
   the available platform, SDK or editor entry point.

Landmass 0.9.4 uses `glam` 0.30 internally. That second copy is acceptable
only if its vectors are converted inside the plugin and never reach our types.
`bevy_rerecast_core` always requires `bevy_camera` and `bevy_light`, which bring
in `bevy_window` and `wgpu-types`. The [server role](runtime.md#before-the-first-session)
allows these type-only crates. It still forbids the renderer, window backend and
GPU device.

### 3D mesh generation

Follow the [bridge example](https://docs.rs/landmass_rerecast/0.4.0/landmass_rerecast/)
first. Establish a small walkable scene independently of gameplay.

1. Provide Bevy asset, mesh and transform facilities. Register `NavmeshPlugins`,
   `Mesh3dBackendPlugin`, `Landmass3dPlugin` and `LandmassRerecastPlugin` in
   that order using the documented defaults.
2. Create an `Archipelago3d` with `ArchipelagoOptions::from_agent_radius`.
   When geometry and transforms are ready, use `NavmeshGenerator::generate`
   with `NavmeshSettings::from_agent_3d`. Match physical radius and height.
3. Keep the returned handle in `landmass_rerecast::NavMeshHandle3d` on the
   bridge’s `Island3dBundle` with `Island` and `ArchipelagoRef3d`. Match
   `On<NavmeshReady>` to the requested mesh. Wait for the correct island
   revision to be queryable before routing. A completed bake can precede
   propagation to Landmass. Avoid a fixed frame delay as the readiness test.
4. Create `Agent3dBundle` with `Agent`, `AgentSettings`, the archipelago
   reference and transform. Set `AgentTarget3d::Point` for the first goal.
   Change geometry, regenerate through `NavmeshGenerator::regenerate` and
   verify old routes cannot outlive the relevant geometry revision.

Use the existing Bevy mesh path first. If collision and visual geometry
differ, qualify a [custom generation backend](https://github.com/janhohenheim/rerecast#backends)
using `NavmeshApp::set_navmesh_backend` to consume selected Rapier collision
snapshots. This adapter is proposed. A ready-made Rapier backend has not been
verified. Keep Rapier as the sole physics solver. Test loading cooked
navigation data on a headless server without a graphics device.

### 2D and floor separation

Use the [official Landmass 2D example](https://docs.rs/bevy_landmass/0.13.0/bevy_landmass/).
Register `Landmass2dPlugin`, create an `Archipelago2d` and validate planar
`NavigationMesh2d` data before adding the `NavMesh2d` asset and `Island2dBundle`.
Drive `Agent2dBundle` through `AgentTarget2d`, `AgentDesiredVelocity2d` and
`Velocity2d`. Provide a separate 2D geometry adapter. The 3D bridge does not
generate a planar mesh from Rapier2D colliders.

Check [sampling tolerances](https://docs.rs/bevy_landmass/0.13.0/bevy_landmass/struct.PointSampleDistance3d.html)
on a bridge over a road. Verify routes, neighbouring agents and avoidance on
closely stacked floors. The [avoidance implementation](https://github.com/andriyDev/landmass/blob/main/crates/landmass/src/avoidance.rs)
uses horizontal motion. Include wrong-floor link selection and false steering
between floors. Use explicit [traversal links](https://docs.rs/bevy_landmass/0.13.0/bevy_landmass/struct.AnimationLink.html)
where gameplay executes a jump, ladder or elevator transition.

### WRECKSHOP movement handoff

This scheduling proposal adapts the upstream examples to the
[authoritative tick](runtime.md#one-authoritative-tick). The current
[physics registration](../../game/shared/physics/mod.rs) uses Rapier's
defaults. Verify schedule alignment before claiming integration.

1. Keep the [bridge conversion](https://github.com/andriyDev/landmass/blob/main/crates/landmass_rerecast/src/lib.rs)
   ahead of [Landmass synchronization](https://github.com/andriyDev/landmass/blob/main/crates/bevy_landmass/src/lib.rs).
   The default navigation sequence in `FixedPreUpdate` is `SyncExistence`,
   `SyncValues`, `Update`, then `Output`.
2. Read desired velocity after `LandmassSystems::Output`. For each authorized
   movement tick, multiply by the fixed simulation interval and set
   `KinematicCharacterController.translation` before Rapier `SyncBackend`.
   Use the [fixed schedule hook](../../engine/rapier/bindings/bevy_rapier/src/plugin/plugin.rs)
   with the shared fixed timestep. Default Rapier registration uses `PostUpdate`.
3. Rapier resolves motion and writes the transform. Never apply the same
   displacement again. After writeback, read the current tick’s
   [effective translation](../../engine/rapier/bindings/bevy_rapier/src/plugin/systems/character_controller.rs).
   Divide by the fixed interval and provide the resulting
   [actual velocity](https://docs.rs/bevy_landmass/0.13.0/bevy_landmass/struct.Velocity.html)
   before Landmass next synchronizes. Ignore stale output from a previous tick.
   The pinned controller adds translation to a local transform. Start with
   unparented physics bodies. For a rotated parent, require an explicit
   world-to-local conversion or reject the unsupported arrangement. Compare
   world displacement, platform motion and velocity feedback on a rotating
   support. Count support motion once.
4. Exercise blocked motion, release, moving supports, cancellation, streamed
   seams and zero or multiple ticks per rendered frame. Check 2D and 3D
   independently. Verify a single owner of movement and one physics step
   per active space per committed tick. Include the [correction test](runtime.md#correction-and-reconnect-checks)
   to catch duplicate updates when Lightyear reruns fixed schedules.
