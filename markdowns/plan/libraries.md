# Library decisions for WRECKSHOP

[Plan](README.md) · [Rust bindings and Bevy integration](bindings.md) · [Source record](audit.md#source-record) · [Core](core.md) · [Editor](editor.md) · [Operations](packages.md) · [Acceptance](acceptance.md)

This register names the library for each job, the check that decides it and the alternatives worth comparing. A candidate is a proposal for comparison. It is never an installed dependency or a second runtime selected automatically.

## Selection order

1. Name the user task, consuming module, target profile, test inputs and required behavior. Inspect the pinned Bevy examples, tools, plugins and optional features first. Do the same for the selected Rapier, Lightyear, Replicon and Wasmtime integrations. Distinguish available source from enabled features in the target graph.
2. Try configuration and a small Rust system around existing APIs. Keep reusable services in the platform. Leave experience policy in packages. Avoid a second representation of the same world, transport, UI surface or asset database.
3. For a demonstrated gap in an unconfirmed choice, evaluate a maintained Rust crate with the same inputs. Check compatibility with the vendored Bevy revision before adopting any plugin. A Rust binding still brings its native dependencies.
4. Follow the [native integration procedure](#native-integration) for a confirmed native choice such as [Glaze](#glaze-and-world-data) or [FastNoise2](#terrain-and-procedural-textures), or a requirement the Rust path cannot meet. The [confirmed integrations](README.md#confirmed-scope) need no further proof of a gap. They still need every qualification check. Preserve the working implementation until the replacement passes. Document scope, costs and evidence.

**Current target ([D-25](decisions.md)).** Develop and validate on Windows x64 only.
Include CPU, worker, headless server and native graphics checks. Defer Linux
setup and all Linux tests to launch qualification. Record Linux as unverified.

**Portability.** Prefer the existing Bevy or Rust interface. Keep target-specific
dependencies, build flags and native handles inside the owning module's adapter.
Keep OS paths and process conventions out of shared package formats and SDK
types. Reuse the same fixtures and expected results when qualifying another OS.

**Release targets.** Launch on Windows and Linux. Apple silicon Mac client, editor and headless server and full-parity Android and iOS clients are required follow-ups. Use Vulkan on Windows and Linux and Metal on Mac. Headless startup requires no display, GPU, microphone or editor. Intel Macs have no launch commitment.

**One implementation.** Pick one library or design per job, build it until it
works and remove what it replaces in the same change ([D-21](decisions.md)). Ship
no second option, compatibility alias or fallback path. Comparisons end with one
choice. Recovering a save, a font or an unsupported device format is product
behavior and stays.

## Platform decisions

| Alternatives considered | WRECKSHOP choice | Decisive check and fallback |
| --- | --- | --- |
| Custom C++ archetypes, Friflo, Flecs, EnTT, SceneTree callbacks | Use Bevy ECS, relationships, schedules, command barriers and task pools. | Compare headless traces and tail latency during physics, streaming, downloads and inference. Tune pool ownership and allocation before testing Taskflow or mimalloc for a measured bottleneck. |
| PackedScene and editor mirrors | Use Bevy scene composition, assets, reflection and world serialization. Keep authored IDs, migrations, nested overrides and undo in Rust. | Save and reload a nested prefab after a schema change. Use a typed adapter for missing fields. No dependence on a future BSN file loader. |
| Controls, custom C++ UI, SDL3 | Build the standalone Rust editor on the [same Bevy pin](../../engine/bevy/Cargo.toml) as the game. Use Bevy UI with Feathers widgets, native cameras, input, picking and scene tools. Reuse the inspection APIs where they fit. Keep game UI independent of editor plugins. | Exercise docking, IME, controller input, mouse capture, DPI and accessibility. Fix gaps in the Bevy integration. There is no fallback toolkit ([D-18](decisions.md)). Exclude SDL3. |
| Jolt, JoltLN, Box2D, Box3D, BoxLN, PhysX | Rapier 2D and 3D with one authoritative CPU step. Keep cosmetic GPU work independent. | Compare contacts, constraints, motors, ragdolls, restore and corrections. Require a named missing joint behavior before considering more articulation support. |
| GameNetworkingSockets, LiteNetLib, LiteEntitySystem, custom replication | Use Lightyear with its Replicon backend. Keep relevance, authority and correction policy in WRECKSHOP. Preserve unrelated debugger and HTTPS clients. | Replay identical loss, join and recovery traces, separating transport from replication. Consider an alternate provider only for unmet connectivity needs. Review its OpenSSL and protobuf inputs separately. No legacy shipping failover. |
| Animation resources and mixer | Bevy animation, transforms, graphs and glTF clips first. | Check skeleton reimport, blend, root motion and event timing. Revisit ozz-animation only for measured fidelity or cost. Retargeting is a separate trial. |
| Git | Use installed Git first and optional Git LFS. Consider [git2](https://docs.rs/git2/latest/git2/) and libgit2 only for a proven deployment or API gap. | Test missing tools, offline edits, asset conflicts and recovery. |
| Tracy, doctest, spdlog, engine debugger | Use Rust tests, Bevy diagnostics, logging and [optional Tracy support](../../engine/bevy/Cargo.toml) behind WRECKSHOP's typed [diagnostics](diagnostics.md). | Measure tracing overhead for schedules, worker calls and I/O. Preserve inspector data and source diagnostics. Exclude remote profiling from releases. Revisit Crashpad only for a missing local diagnostic. |
| Native editor extensions | Use the [editor-only Wasm operation set](core.md#creator-tools-and-project-play) for all creator tools, including C++ compiled to Wasm. The [native editor](editor.md) owns windowing, Bevy integration and desktop-only internal libraries. | Install and activate an editor-tool guest locally. Exercise a command, panel, inspector, gizmo, import and typed diagnostic view through the [public SDK](creator-api.md). Disable the guest and verify its callbacks stop. Play the authored result through the standard project loader with the tool absent. |

## Navigation, terrain and authoring

**Confirmed in Voice.** Use Landmass and Rerecast through their existing
Bevy integrations for [2D and multi-level 3D navigation](runtime.md#character-navigation).
Check route planning, local avoidance and physical movement separately. Use one public navigation
contract. Give 2D and 3D separate results. A flat route drawn in a 3D scene
does not prove that an agent can choose between a bridge and the road below.
Check the pinned [Rapier controller](../../engine/rapier/bindings/bevy_rapier/src/control/character_controller.rs)
for collision-aware motion, steps and slopes. Verify the selected plugins
against the actual Bevy revision before shipping.

| Responsibility | Selected approach or first comparison | Qualification and alternatives |
| --- | --- | --- |
| Routes and baking | Use [Landmass](https://github.com/andriyDev/landmass) for 2D and 3D agents, [Rerecast](https://github.com/janhohenheim/rerecast) for 3D walkable surfaces and a separate 2D mesh input. | Check floor separation, tile updates and streaming. [Vleue Navigator](https://github.com/vleue/vleue_navigator) with [Polyanya](https://github.com/vleue/polyanya) and [Recast and Detour](https://github.com/recastnavigation/recastnavigation) remain comparisons for identified gaps. |
| Avoidance and AI | Use Landmass for local avoidance. Use ECS state and bounded requests for behavior, with editor views for state machines and behavior trees. | Check opposing crowds, blocked doors, floor separation and step budgets. Keep one steering owner per agent. Preserve LimboAI scenarios. Compare dodgy_2d, DetourCrowd or RVO2 only for a demonstrated gap. |
| Terrain and procedural textures | Use [FastNoise2 with FastSIMD](#terrain-and-procedural-textures) for seeded graph and grid sampling on Bevy tasks. | Compare point samples, complete grids, tiled seams and CPU dispatch. Preserve edited cells. Use the Rust noise crate and FastNoiseLite only as comparison inputs. |
| Scene, grid and solid editing | Use Bevy scenes, mesh data, picking, transforms and editor commands. Model grid placement and tile layers as authoring tools. | Evaluate a mesh boolean library only for named CSG operations. Check manifold output, material boundaries, snapping, undo and export. Avoid a second scene graph. |
| Source import | Use Bevy glTF first with Blender GLB, extras, animation and normalized metadata. Preserve a reproducible export recipe. Any later Blender conversion is an explicit, isolated author action that asset contents can never start. | Consider fastgltf only for a measured glTF gap. Use ufbx in a separate cooker if direct FBX becomes required. Keep any Blender authoring RPC separate from download services. Check pivots, scale, skins, dependencies and overrides after reimport. |
| Mesh processing | Inspect the [Bevy meshlet processor](../../engine/bevy/crates/bevy_pbr/Cargo.toml) and [Rapier convex decomposition](../../engine/rapier/bindings/bevy_rapier/src/geometry/collider_impl.rs) before adding tools. | Evaluate meshoptimizer through meshopt for unmet optimization tasks, xatlas for missing lightmap UVs and a separate V-HACD cooker only if existing decomposition fails. Compare silhouettes, UV overlap, collision quality, determinism and memory. Keep source processors out of player and server builds. |
| Images and texture streaming | Check [Bevy image features](../../engine/bevy/Cargo.toml) per target, including JPEG, WebP, EXR, Basis Universal and KTX2. Test embedded and external images. Separate mip residency from world streaming. | Convert in the cooker when runtime formats are unnecessary. Compare libktx, Basis encoders or TinyEXR only where feature coverage fails. Measure alpha, color space, HDR range, mip quality, memory and device formats. No default SDL_image dependency. |
| Text, languages and vectors | Use [Bevy text with Parley and Swash](../../engine/bevy/crates/bevy_text/Cargo.toml), Bevy input and accessibility services, and Feathers text fields in the editor. Test complex script features and shared translation keys under the [localization rules](packages.md#localization). | Trial targeted HarfBuzz, FreeType, ICU or msdfgen support only for reproduced shaping, fallback, locale or scaling gaps. Cook SVG icons first. Compare RTL, IME, mixed fonts, controller navigation, screen reader output and world panel clarity. |
| Lighting and shaders | Bevy PBR, lightmaps, rendering tools, wgpu, WESL and Naga. Use Rapier queries for gameplay and Bevy picking for authoring. Evaluate Solari on qualifying hardware. | Check stock lighting first and add an offline baker only for uncovered lightmap production. Keep native resolution. No custom NRI, D3D12-only backend, CUDA requirement, FSR upscaler or shader graph. Keep any offline compiler comparison out of shipping paths. Do not remove transitive wgpu tooling by name. |

**Compressed meshes.** Test KHR and EXT meshopt compression with
[Bevy's glTF decoder](../../engine/bevy/crates/bevy_gltf/Cargo.toml#L16).
Exercise required extensions, optional extensions with uncompressed fallback
and missing or invalid fallback data. Report unsupported required inputs
at import. Compare vertex attributes, indices and bounds after a clean
cook and export. Decoding a compressed buffer and generating
[meshlets](../../engine/bevy/crates/bevy_pbr/Cargo.toml#L30) are separate
jobs. Inspect the shared meshopt dependency before adding an optimizer.

### Character navigation integrations

Use the existing plugins together. Follow the [plugin authors' examples and WRECKSHOP schedule](bindings.md#navigation-with-community-bevy-plugins) for the two dimensions.

| Integration | Responsibility |
| --- | --- |
| [bevy_landmass](https://docs.rs/crate/bevy_landmass/latest) | Maintain navigation regions, agents, route following and avoidance in Bevy. |
| [bevy_rerecast](https://docs.rs/crate/bevy_rerecast/latest) | Generate walkable navigation geometry from approved 3D inputs. |
| [landmass_rerecast](https://docs.rs/crate/landmass_rerecast/latest) | Feed generated Rerecast meshes to Landmass. Validate updates, removal and regeneration across cell boundaries. |

[Rapier's controller](https://rapier.rs/docs/user_guides/bevy_plugin/character_controller/)
resolves requested motion. Feed the resulting displacement back to navigation.
The [Exofactory example](https://exofactory.net/blog/2026-07-05/) uses Avian.
Verify a geometry adapter for our Rapier and Bevy mesh inputs without adding a
second physics engine. Check the patched Bevy and math crate graph together.
The [Oxidized Navigation maintainer](https://github.com/TheGrimsey/oxidized_navigation)
has deprecated that plugin and recommends Rerecast.

- In 2D, build a navigable mesh from level geometry. Check a maze, opposing
  agents in a narrow corridor, moving blockers and unreachable goals.
- In 3D, exercise stacked floors, stairs, slopes, a bridge, a one-way drop,
  an elevator and a closing door. Walkable surfaces alone do not prove free
  flight or underwater routing.
- For both, separate short-term steering from invalidated routes and mesh
  rebuilds. Check cancellation and streamed seams headlessly. Measure route
  correctness, generation time, replanning latency, memory and crowd cost.

If a required case fails, the original C++ comparison can use
[recastnavigation-sys](https://docs.rs/crate/recastnavigation-sys/latest)
for Recast, Detour, TileCache and Crowd. Check native build ownership,
2D plane mapping and the interaction between [DetourCrowd](https://recastnav.com/classdtCrowd.html)
and Rapier before considering a change. Keep the comparison outside the selected stack.

### Terrain and procedural textures

**Confirmed in Voice.** Use FastNoise2 with a pinned FastSIMD revision.
Xmake builds one native copy. Check the [Rust bindings and exported symbols](bindings.md#fastnoise2-and-fastsimd)
against that build before choosing the wrapper. Add a shim only for missing
operations. A Rust service accepts
versioned generator recipes, seeds, coordinates, spacing and output dimensions.
Schedule batches through Bevy tasks. Keep terrain generation and procedural
texture tools on the same sampling path. Pass complete buffers across the
adapter to avoid a native call per sample.

Preserve editable node graphs, encoded graph round trips, domain warping,
2D, 3D and 4D point queries, 2D and 3D grids and tileable 2D textures.
Keep graph previews in authoring tools. Persist generator and graph versions
with the world. Reopen adjacent cells and verify that hand edits survive an
upgrade. Reject unsupported recipes with a clear error.

For [R2](acceptance.md#native-and-guest-foundation), compare scalar and
supported SIMD paths with fixed seeds. Measure seam error, latency, throughput,
temporary memory and copy cost. Include a large batch and concurrent requests.
Use [Bevy's city example](../../engine/bevy/examples/large_scenes/bevy_city/src/generate_city.rs)
as a simple Rust noise reference. Keep graph compatibility and speed as
separate results.

### Shader source and compilation

Use the same `.wesl` source format as [Bevy's material example](../../engine/bevy/assets/shaders/custom_material.wesl)
and [built-in rendering code](../../engine/bevy/crates/bevy_pbr/src/atmosphere/aerial_view_lut.wesl).
The pinned [shader loader](../../engine/bevy/crates/bevy_shader/src/shader.rs)
accepts WESL and plain WGSL. Its [shader cache](../../engine/bevy/crates/bevy_shader/src/shader_cache.rs)
resolves WESL imports and compiles the source to WGSL. Use that path for creator
previews and gameplay. Keep one editable source per shader. A creator does
not need to maintain a generated WGSL copy or a WRECKSHOP-specific language.

Keep the [addon package contract](editor.md#shader-assets) narrower than
the engine loader. Author WESL alongside Wasm or ship a shader-only package.
The [graphics checks](acceptance.md#graphics) still need to establish preview
and runtime parity, resource limits and device behavior.

## Services and distribution

The optional [Bevy Steamworks integration](../upstreams.md#steamworks-compatibility)
owns desktop client initialization and callbacks. Plan [Workshop delivery](packages.md#distribution)
after local packages. It does not require Lightyear's Steam transport.
WRECKSHOP owns its cross-platform anti-cheat independently of Steam, VAC or EAC. Server authority
and detection are separate responsibilities. Preserve offline and modded play.

| Need | Proposed direction | Comparison and release boundary |
| --- | --- | --- |
| Playback, voice and capture | Use [Bevy audio and Rodio](../../engine/bevy/crates/bevy_audio/Cargo.toml) for playback. Check capture against the existing [CPAL](https://docs.rs/cpal/latest/cpal/) version. Select [one Rust binding to libopus](bindings.md#opus-voice-chat) per target. | Check mixing, device changes, packet loss, delay, push-to-talk, spatial, team and radio channels separately. Compare the native Opus API if the binding misses required controls. Defer Amplitude Audio and Steam Audio until a specific workload fails. |
| Offline English recognition and synthesis | [sherpa-onnx](#offline-speech) is the official engine for speech-to-text and text-to-speech. Use CPU ONNX Runtime. Evaluate Rust bindings first, then a small native adapter for missing operations. | Qualify recognition and synthesis independently. Preserve captions and screen readers. Require offline operation without implicit downloads, a cloud account or dedicated-server inference. |
| Data and conversion | Use [Glaze](#glaze-and-world-data) for high-performance structured data, queries and conversion. Keep the existing Serde and TOML reader for current package definitions during qualification. | Compare identical records, exact large IDs, finite values, Unicode, ordering, errors, latency and memory. Keep archive import and platform schemas distinct. |
| Persistence and reporting | [DuckDB](#one-database-engine) is the official database for every role. Use Rust services and separate stores for live records, local worlds, hosted workloads and rebuildable indexes. | Verify offline play, concurrent transactions, analytical queries, service failure, backups and restore on the same engine. |
| Distribution and networking providers | Use local packages first. Evaluate [Steamworks Rust bindings](https://docs.rs/steamworks/latest/steamworks/) for Workshop after testing existing integration points. Keep Steam delivery separate from online sessions and any relay provider. | Verify free publication, subscriptions, collections, updates, unavailable pins, interruption and offline recovery. Use the native Steamworks SDK through an adapter if bindings lack required operations. Check platform redistribution and provider access separately. No Steam dependency for local play. WRECKSHOP runs its own [relay](packages.md#hosting-and-community) at launch and developers may supply another ([D-03](decisions.md)). Its software is not yet selected. Compare maintained options before writing one. |
| HTTPS, updater and hosted APIs | Use one platform download client for launcher, editor and updater. Compare a maintained Rust HTTP client with libcurl for unmet proxy, resume or cancellation requirements. Prefer a Rust service for the directory, issues and compatibility reports. | Keep Drogon as a backend-only comparison. No second registry or obligatory package archive. Test status reporting, recovery and service cost. Give every transfer a named platform purpose. Offer guests no general URL operation. Test the [transfer cases](packages.md#activation-and-recovery). Keep TLS and release decisions with Daybreak. |
| Content IDs and release metadata | Verify every package by its exact digest. Sign only the game itself ([D-07](decisions.md)). Compare BLAKE3 for content IDs and keep the existing SHA-256 source receipts separate. Verify the chosen digest with published vectors and equal cooks. Daybreak reviews libsodium and TUF as candidates for signing game updates. | Keep package publisher identity, platform updates, transport and grants independent. Manual verified platform releases remain the baseline until unattended updates qualify. No automatic provider substitution or custom cryptography. Creators need no key. Players and hosts learn of a blocked release when they next connect. |
| Compression and archives | Reuse the selected Bevy KTX2 and Zstd path for textures. Evaluate LZ4 only for a separate workload with measured latency and size. | Keep trusted authoring archives separate from installed packages. Review actual zstd, zlib and minizip inputs and patches with Daybreak. No Godot PCK dependency or archive mounting as a game. |
| Asset and platform extensions | Keep full OpenUSD, Eigen, Rhubarb, Blast, Flow, SDF collision and advanced fluid effects outside the initial distribution. Evaluate Bevy tone mapping before a separate AgX path. | Reopen with an owned scene and measured requirement. Start with authored fracture pieces, ordinary physics and material effects. Use native-resolution comparisons. |

### Offline speech

**Confirmed in Voice.** Use the [official sherpa-onnx Rust API](bindings.md#speech-and-voice) for both directions. Require English
recognition and synthesis at launch. Start the model comparison with streaming
Zipformer for recognition and VITS LJ Speech for synthesis. The engine decision
does not approve individual model weights or voices. Pin the runtime, models,
vocabulary, voice assets and redistribution notices separately.

Test spoken tool selection, partial and final captions, voice choice, rate,
volume, pause, resume, stop and cancellation. Measure accuracy, time to first
text and audio, intelligibility, CPU, memory and frame impact while building.
Repeat offline, with missing models, interrupted installation and device loss.
Keep text input available. Opus handles voice chat independently. See
[speech and community services](packages.md#hosting-and-community).

### One database engine

**Confirmed in Voice.** [DuckDB](https://duckdb.org/overview/) is the official
database across all roles, even if the distribution is heavier.
Use multiple isolated stores where needed.
Keep local play independent of a network connection and scope hosted writes
to the owning service. Preserve the [save contract](packages.md#saves-and-services).

| Workload | Required comparison |
| --- | --- |
| Offline worlds, profiles, launcher and updates | Cold start without a hosted service, checkpoint, upgrade, rollback, restore and orderly shutdown. Include installation and lifecycle costs for a bundled local process. |
| Dedicated worlds, player records and inventory | Exercise simultaneous independent trades and competing edits during a checkpoint. Keep acknowledged actions durable exactly once through a crash. Measure commit latency, queue depth and simulation impact. |
| Hosted directory, issues, compatibility and dashboards | Compare concurrent updates, service ownership changes, outages, retries, backups and recovery. A single-writer queue alone does not establish acceptable throughput. |
| Asset indexing, profiling, reporting and analytics | Rebuild indexes from source. Measure scans and aggregations on separate snapshots while live saves continue. Record memory, disk and tail latency. |

Use embedded DuckDB for local data and behind a Rust service for hosted use. Run one
owning process per writable file. Exercise [concurrent writers](https://duckdb.org/docs/current/connect/concurrency)
on both separate and contested records. Commit the debit, credit and retry
receipt in one transaction. Confirm that short writes remain responsive under
load while analytical jobs read separate snapshots. Verify offline recovery
on real Android and iOS devices as well as the desktop platforms.

Qualify the [official DuckDB Rust binding](bindings.md#duckdb) with a single native DuckDB build. Keep SQLite,
PostgreSQL and SurrealDB as comparison references. A client crate or an
optional protocol such as Quack does not establish engine capability.
If a required workload fails, record its inputs and the measured shortfall.
Bring the tradeoff to Voice before changing the backend or release scope.

### Glaze and world data

**Confirmed in Voice.** Glaze is the selected data library. This is a plan
decision. The [current manifest reader](../../game/shared/schemas/mod.rs)
uses Serde and TOML. Keep the public file formats stable. Preserve Bevy's own
serialization dependencies and avoid a second parser for the same production task.

| Responsibility | Owner and qualification |
| --- | --- |
| Scene composition and snapshots | [Bevy's world builder](../../engine/bevy/crates/bevy_world_serialization/src/dynamic_world_builder.rs) selects entities, registered components and resources. WRECKSHOP maps durable IDs, versions and references. Round-trip a gate, its hinge and a sensor without copying transient runtime state. |
| Typed documents and conversion | Use Glaze behind a Rust API for structured records. Exercise JSON text and UTF-8 input, JSON Pointer, JMESPath queries, JSON Patch, Merge Patch and SQLite JSONB. Compare BEVE round trips for byte, signed 32/64-bit and floating-point 32/64-bit arrays. Record which operations the editor, asset tools and runtime actually consume. SQLite JSONB compatibility does not select the save database. |
| Durable records | The [storage service](packages.md#saves-and-services) owns transactions, recovery and the commit that publishes a matching set of records. Test that a restart during an inventory transfer yields one durable outcome. |

Use Xmake to pin Glaze headers and build a [small C++23 adapter](bindings.md#glaze) under the
[native integration procedure](#native-integration). Keep C++ objects and
exceptions inside that adapter. Pass typed values or length-delimited buffers
with explicit ownership. Keep the old Godot bindings out of the Rust host.

For [R2](acceptance.md#native-and-guest-foundation), use the same valid and
invalid documents for Glaze and the relevant Rust baseline. Include tiny
manifests, large scene documents, partial reads, queries, patches and packed
arrays. Measure parse, write and query time, allocations, peak memory and
adapter copies separately. Report cold and warm results and end-to-end costs.
Check exact IDs, error positions, numeric ranges, duplicate keys and round
trips before comparing speed. Record unsupported operations explicitly.

## Guest toolchains

Use the [language catalog](../../sdk/languages/README.md) and [worker contract](runtime.md#keep-the-existing-movement-abi). Cargo links the local Wasmtime Rust crate in the isolated worker. Do not import EGP's C API host or install a CLR in the game.

- Use WASI SDK 35.0 Clang and sysroot as the Windows x64 baseline for C, C++, the Luau VM and the custom C# reactor. On 31 December 2026 (UTC) the movement guest in each of those four languages built with this pin on Windows x64 and passed all 51 movement ABI v2 worker checks. The C# build included the generated headers, static Mono link and final import check. The [Wasm guide](../wasm.md) records the run. Addon package verification on this pin is still pending. Build Rust and Zig guests with their own pins. Keep C3, Odin and AssemblyScript independently buildable.
- Use the current Luau Wasm interpreter. No native script fallback.
- Keep managed C# on .NET 11 Mono inside Wasm with an external compiler, shared distribution artifacts and private payloads. C# has no fixed memory target ([D-14](decisions.md)). Measure and report live memory per instance, load time, disposal and failures independently of download size.
- Compile, package, load, edit, reload, restart and roll back the same stateful tool across all supported targets. Test individual languages before composition. Preserve ABI fixtures and keep WIT as derived documentation where useful. Record tool, sysroot, runtime, import surface, export names and actual payload identity. A failed target stays unqualified.

## Import, media and tool features

Each build role has its own dependency graph. Record the consumer, generated
output, dynamic loads and installed files for every feature it selects. Do not
ship a whole editor module to recover one feature.

| Feature | Requirement and test |
| --- | --- |
| Text, fonts and SVG icons | Check the game and editor UIs against the same multilingual samples. |
| Texture compression and streaming | Map source formats to target cooks. Require supported device formats, fallback textures and bounded residency. Keep encoders in tools. |
| BMP, HDR, JPEG, TGA, EXR and WebP images | Decode in the selected profile or convert at import. Preserve PNG and compare a reference image per supported format. |
| Solid editing, FBX, grids, mesh optimization, convex cooking and UV creation | Start with glTF. Qualify each separately and keep UV creation in authoring only. Verify a clean export without the source tools. |
| Lightmap baking and ray queries | Keep baking in the editor and runtime use separate. Test UVs, selection, collision queries and packaged lighting. |
| Interactive music, MP3, Ogg and Vorbis | Evaluate Bevy playback per format. Test transitions, seeking and synchronization. Keep Opus voice independent. |
| Theora video | Decide import or conversion separately. |
| TLS and ZIP | Inventory actual HTTPS, platform and tool callers. Daybreak owns release review. |
| Object inspection | Development builds only. Verify its absence from release. |
| Tilemaps, device cameras and XR | Evaluate each separately. A Bevy view camera captures no device camera. Launch promises neither device capture nor XR. |

## Native integration

Use [one Rust owner per feature](bindings.md#module-ownership). Verify each
gameplay operation from Bevy before publishing a [guest binding](abi.md).
Keep service implementations and vendor adapters out of the guest SDK.

1. For an unconfirmed dependency, document the failing Rust or Bevy case, including target, input, expected output and cost ceiling. For a confirmed one, document the consumer, target, inputs, expected output and cost ceiling. Prefer a supported binding over a new wrapper. For heavy authoring tasks, consider a standalone cooker so the player reads only cooked assets.
2. Assign a single owner for each native build. Cargo manages the Rust dependency graph. Use Xmake for external native sources outside Cargo. Avoid compiling the same library through both. Record source revision, archive and patch digests, licenses, notices, compiler, features, transitive inputs, ABI options, link mode, target, installed hashes and the consumers tested. A missing entry for a shipped feature blocks its release. Never treat a trial revision as a release lock.
3. When a C or C++ adapter is required, keep the native boundary behind a Rust API with explicit lifetimes, buffer ownership, errors and shutdown. Scope it to the owning platform tool or service. Editor-only native dependencies belong to the built-in desktop host. Creator tools consume typed WRECKSHOP operations through Wasm. Keep Daybreak review separate for protected decisions.
4. Compare cold and warm runs, memory, latency distributions, correctness and recovery at equal durability and quality. Reject a faster result that changes the outcome. Test offline rebuilds, clean packaged startup, missing optional components, a missing or incompatible native library that the error names, removal and rollback to the last verified manifest. Reject an incomplete dependency record. If a required capability cannot be delivered, take the scope tradeoff to Voice.
5. Validate each target profile independently. Follow the [check order](delivery.md#qualification-order) for stages and prerequisites. Use the [acceptance register](acceptance.md) for evidence. None of these comparisons grants a pass by itself.

### Windows link checks

Windows builds use the LLVM target `x86_64-pc-windows-gnullvm`
([D-10](decisions.md)) under the [Windows target rules](audit.md#windows-target). Neither
GNU nor the Microsoft toolchain is an option.

Record a separate result for each integration below. Link each one before
stage 2 uses it. Tooling & Builds leads and Engine supplies
the test call.

| Library | Build input | Smallest real call |
| --- | --- | --- |
| DuckDB | `bundled` source build | Commit, reopen and read one row |
| sherpa-onnx with ONNX Runtime | Source build of both | Load a model and process one short clip |
| Bevy editor | Editor target with `bevy_feathers` from the workspace Bevy pin | Open a window, draw a Feathers control beside the native viewport, focus it and close cleanly. Reuse this trial for [EDIT-01](editor.md#viewport-trial). |
| Glaze adapter | C++23 source build | Read a valid record and return one parse error |
| FastNoise2 with FastSIMD | Source build | Generate one grid and release its handle |
| Opus | Each [binding route](bindings.md#opus-voice-chat) considered | Encode and decode one frame |

- **One toolchain.** Compile C and C++ with the pinned LLVM tools and the same C
  runtime and C++ library throughout. Never link Microsoft C++ objects.
- **Published libraries.** The sherpa-onnx Windows archives are named for the
  static Microsoft runtime (`MT`), so expect them to target MSVC. Use them only
  to compare results and never ship them.
- **Generators.** `fastnoise2-sys` 0.2.0 declares `bindgen` and `cmake` as
  dependencies. Pin CMake and libclang, or use checked-in bindings that need
  neither.
- **Pass.** Build offline from pinned inputs, run the call on Windows without
  the build tools on `PATH`, shut down cleanly and list every loaded DLL. A
  compile alone, a missing symbol, an unlisted DLL or an implicit download
  fails the check. Record the compiler, target, C++ runtime and link mode.
- **If one fails.** Record the exact error and fix it until it links and runs.
  Patch the source, or build it as a separate DLL with a plain C interface using
  the same LLVM tools. Ship only the one route that works. The side that
  allocates memory frees it. Take a gap that cannot be fixed to Voice. A pass is
  link evidence only.

## Mobile client parity

Android and iOS clients have the same addon-facing contract as desktop. Qualify the very same versioned packages across all nine languages. Keep the same API, events, permissions, denial behavior, lifecycle and observable results. A reduced mobile SDK, per-platform creator rewrite or replacing client execution with server logic does not pass.

| Gate | Required evidence |
| --- | --- |
| Build | Use the [vendored Bevy mobile projects](../../engine/bevy/examples/mobile) and [Wasmtime targets](../../engine/wasmtime/docs/stability-tiers.md) as inputs. Record device architecture, OS, renderer, package identity and runtime. An installable app only closes this gate. |
| Runtime | Replay identical desktop and phone fixtures with matching input actions. Compare addon results, client prediction, save and rejoin, focus loss, suspend and resume, memory pressure and error recovery. Validate touch and controller mappings through the same public actions. |
| Protection | Require Daybreak evidence for equivalent isolation, grants, resource limits, fault recovery and private state. A different host implementation may qualify only if it meets the same guarantees. A Wasm target alone cannot establish this. |
| Distribution | Evaluate bundled and downloaded packages independently for each channel. Record unresolved restrictions as blockers. Keep local and modded play independent of optional online protection. No assumption that an SDK's general OS support extends to its anti-cheat client. |

Mobile clients are required after Windows and Linux launch. Dates, mobile
editors and mobile dedicated servers remain uncommitted.
