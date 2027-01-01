# Bevy and EGP audit

[Plan](README.md) · [Bevy architecture](core.md) · [Runtime](runtime.md) · [Editor](editor.md) · [Delivery](packages.md) · [Test register](acceptance.md)

## Source record

The six EGP Draft 11 planning documents were reviewed on 27 December 2026, and their requirements now live in the plan sections below. The [fixture index](coverage/fixtures.md) separates the individual scenes, supporting files and registry IDs. Use the [library register](libraries.md) to compare Bevy capabilities, Rust options and native fallbacks.

The reviewed EnhancedGodotProject reference was commit `250464515e856dde6c06e39b7cde4b2c8e73c6fd`, with `Plan/` tree `b6c7ebca49e44a560bbd641b50b348bc25755503`. The ignored local archive is read-only, optional and unnecessary for building, testing or using WRECKSHOP. Its proposals, schedules, staff instructions and test outcomes are historical. They cannot override a current decision or count as a result. Reviewing a source establishes no playability, performance, compatibility, packaging, store acceptance or release readiness.

| EGP input | What transfers | WRECKSHOP disposition |
| --- | --- | --- |
| `EGP-Master-Plan.md` §§1–6 | Decisions, layout, package unit, resolution, hosting and sequence | Use WRECKSHOP realms and tooling. Bring the multiplayer proof forward. Keep restart, recovery and dependency semantics. |
| Master §§7–12 | Product, extensibility, opt-in multiplayer, tools, operating experience and measurements | Retain public Sandbox and blank mode, shared creation, communications and reproducible traces. Apply the revised platform and 144 Hz targets. |
| Master §§13–15 | Engine rewrite, physics, UI, guest contracts | Replace Godot migration work with the native Bevy baseline, Rapier, host-owned SDK and bounded Wasmtime exchanges. |
| Master §§16–18 | Workshop, public release and older commitments | Carry local-first distribution, community tools, launch evidence and unresolved product tests forward. |
| Master §§19–23 | Libraries, managed-code removal, networking, storage and speech | Keep the behavior and comparative trials. Use Rust host services, Lightyear/Replicon and guest C#. Qualify missing services individually. |
| `EGP-Technical-Specification.md` §§1–3, 6–9 | Execution, ABI, world, player authority, services, order and exercises | [Runtime boundaries](runtime.md), [eleven exercises](acceptance.md#creator-exercises) and [implementation sequence](README.md#delivery-order). |
| Technical §§4–5, 10–12 | Profiles, persistence, editor, Git, service semantics and compatibility | [Delivery and recovery](packages.md), [editor workflows](editor.md) and the release register. |
| `EGP-Acceptance-Matrix.md` | All 57 source check IDs with dependencies and intended failure cases | [Crosswalk](acceptance.md). Preserve independent pass decisions. Explicitly replace or retire historical engine-only work. |
| `EGP-Shader-Packs.md` §§1–6 | Source assets, typed resources, admission, device limits, cache, parity and retirement | [WESL through Bevy](editor.md#shader-assets). Drop Godot shader conversion, Slang and a Vulkan-only binary format as prerequisites. |
| `EGP-Embedded-Source-Audit.md` §§1–3, 4–8, 9–11 | Evidence discipline, library overlap, scene and addon behavior, regression ownership | Inventory the six local upstream trees and WRECKSHOP fixtures. Keep behavior tests for reused concepts. Exclude Godot module counts, obsolete removals and inherited pass totals. |
| `EGP-Roadmap-Coverage.md` §§1–5, 6–9 | Older framework goals, API exercises, missing evidence and historical regressions | Use as a gap check. Preserve reusable frameworks, offline play and creator journeys. Superseded proposals and missing historical inputs confer no current support. |

The separate December 5 original and the live Gantril plan were unavailable, so neither counts as a reviewed source.

## Where WRECKSHOP differs

The core in `game/` owns native gameplay integrations. Sandbox, modes and
every other creator package run gameplay through the [same Wasm boundary](core.md#wasm-gameplay-boundary).
Use the [empty and interchangeable experience tests](core.md#make-the-separation-testable)
to catch hidden dependencies. Preserve each historical check ID while applying WRECKSHOP’s [qualification order](delivery.md#qualification-order) and acceptance criteria.

The [binding review](bindings.md) distinguishes existing plugins, Rust
wrappers and proposed adapters. The [current C header](../../sdk/abi/abi.h)
and [worker records](../../game/runtime/bindings/mod.rs) describe movement
v2. The [Rust example](../../addons/rust/movement/shared/src/addon.rs) and
[C# tick types](../../sdk/languages/csharp/Tick.cs) separate typed gameplay
from byte layout. The [creator SDK design](abi.md) extends that separation
to all languages. The existing fixtures do not establish generated SDK
parity, runtime service removal or end-to-end performance.

**Capability review.** For each [creator task](creator-api.md), distinguish
what the pinned source offers, what a role builds and registers, and what
a creator can actually invoke. Trace each platform operation to its Rust
owner, public contract, consumer and [executable SDK cases](sdk-tests.md).
Trace a [creator-defined service](contracts.md) to its Wasm provider.
A missing operation, binding or independent observation leaves that task
open. Require a complete original game and a reusable addon on stock
binaries in addition to the individual operation tests.

| EGP assumption | WRECKSHOP decision and consequence |
| --- | --- |
| Rewrite eight runtime systems inside a Godot fork | Reuse Bevy's ECS, schedules, scene composition, loaders, renderer, input, UI, animation and audio. WRECKSHOP provides the product contracts, authority, creator workflows and tests that integrate them. |
| Jolt, custom replication and GameNetworkingSockets | Rapier handles 2D and 3D, starting with 3D. Use Lightyear's transport and Replicon integration. Keep authorization, relevance, resync and prediction tests. No second gameplay world or network stack. |
| Custom C++ UI for every surface | Use Bevy UI in both products. The standalone Rust editor adds Feathers widgets and a native Bevy viewport. |
| Native C++ editor extensions | Keep commands, panels, inspectors, gizmos, document edits, imports and diagnostic tools. Run every creator extension as a locally activated Wasm guest, including C++ compiled to Wasm. Use [editor-only operations on the common public C ABI](abi.md#authoring-and-gameplay-operations). Exclude creator DLLs, direct Bevy links and native API mirrors. |
| Slang embedded in Wasm and Vulkan on both targets | WESL assets beside Wasm, through Bevy/wgpu. Add Metal for macOS. Keep independent admission, device budgets, protected surfaces, native resolution and visual comparisons. |
| Eight guest languages with three priority SDKs | Retain all nine WRECKSHOP fixtures. Rust goes first for live movement. C++, managed C# and Luau prove independent tool, sensor and alarm interoperability. Qualify each supported operation in every language and applicable context, including authoring. |
| Hinged gate as the first demo and 120 FPS required for launch | Prove one shared moving object first. Measure 128 builders at 60 Hz and native 1440p at 144 Hz as stretch targets. Preserve EGP's measurement rigor. |
| Legacy engine pin repair and deletion program | Maintain six vendored Git subtrees, Cargo patches and a shared Xmake entry point. Preserve provenance and fixture intent. No EGP source, removal work or team procedures become build inputs. |

## What was checked

Follow the [subtree workflow](../upstreams.md) to distinguish upstream pins from local patches. The root [Cargo workspace](../../Cargo.toml) redirects plugin dependencies to local trees. Upstream Bevy is a development snapshot. Its compatibility versions and shared `glam` changes are local. Recheck these seams when updating any engine.

| Source in `engine/` | Upstream commit | Integration surface |
| --- | --- | --- |
| [Bevy](../../engine/bevy) | `257d66e43afe776153eedb680bbf9171cd712f27` | ECS, platform services and renderer |
| [Rapier](../../engine/rapier) | `475caa3ff4646fd9a796b67d14116256f4962bc7` | Two physics libraries and Bevy bindings |
| [Lightyear](../../engine/lightyear) | `e9992b7bc47b0829fcdd38394092b9a690c44969` | Protocol, connections, transport and timing |
| [Bevy Replicon](../../engine/bevy_replicon) | `6b8c5f49493baf1051c4448b3cb6b3e0a76f1736` | Lightyear's replication backend |
| [Bevy Steamworks](../../engine/bevy_steamworks) | `649838f9fec757703a817b08d6fdfd66ad88cb3c` | Optional desktop initialization and callbacks, with local Bevy compatibility patch |
| [Wasmtime](../../engine/wasmtime) | `2984ebe33cde25d67ea118063785fd101690c13b` | Worker-side Wasm engine and compiler |

To reproduce the Windows normal-dependency view, use the [workspace tooling](../skills/tooling.md) after setup. Record upstream pins and the following arguments to the pinned Cargo through the workspace task. Keep Cargo's default deduplication. Count unique first-level folders below `engine/bevy/crates/` found in the resolved local paths. Count nested macro crates under their parent folder. A feature list, a source directory, a plugin registration and observed behavior are four different things.

```text
tree --locked --offline -p wreckshop --prefix none --format '{p}|{f}' --edges normal
tree --locked --offline -p wreckshop --all-features --prefix none --format '{p}|{f}' --edges normal
tree --locked --offline -p wreckshop-worker --prefix none --format '{p}|{f}' --edges normal
```

At the `ed2064dd` baseline **59 of 67** top-level Bevy crate directories appear in the normal Windows host graph. The table omits the common `bevy_` prefix. The first seven groups appear in the graph. The last group is outside this configuration.

| Area | [Local crate directories](../../engine/bevy/crates) |
| --- | --- |
| App and world | `app`, `ecs`, `internal`, `reflect`, `state`, `tasks`, `time`, `transform`, `platform`, `ptr`, `utils` |
| Common code | `annotations`, `derive`, `encase_derive`, `macro_utils`, `math`, `curve`, `shape`, `fuzzy`, `diagnostic`, `log` |
| Content | `asset`, `audio`, `animation`, `gltf`, `image`, `scene`, `world_serialization` |
| Display and input | `window`, `winit`, `input`, `input_focus`, `gilrs`, `camera`, `camera_controller`, `picking`, `clipboard`, `settings` |
| User interface | `a11y`, `text`, `ui`, `ui_render`, `ui_widgets` |
| Graphics | `render`, `extract`, `core_pipeline`, `shader`, `mesh`, `material`, `color`, `light`, `pbr`, `post_process`, `anti_alias`, `solari` |
| Sprites and diagnostics | `sprite`, `sprite_render`, `gizmos`, `gizmos_render` |
| Outside the standard graph | `android`, `bsn`, `dev_tools`, `dylib`, `feathers`, `inspector`, `reflect2`, `remote` |

In that same baseline, `dev-remote` added `bevy_remote` with HTTP support and `bevy_dev_tools`. Enabling both developer options added `bevy_dylib` as well. That resolved 62 directories. Record the new `steam` feature separately in future comparisons. These switches do not enable every feature in the upstream Bevy workspace. For example, neither configuration resolves the standalone `bevy_bsn` crate. The lockfile alone also includes packages such as Avian that are absent from the standard host graph.

## Capability findings

| Area | Evidence at this revision | What the platform still needs |
| --- | --- | --- |
| Startup and catalog | [Startup](../../game/main.rs) routes offline inspection, guest-free startup, joining and hosting. [Project selection](../../game/runtime/selection.rs) reads package definitions from disk. [Blank](results/CORE-00.md) needs no mode or addon. | Generalize hosting beyond the Rust movement fixture. Compare the selected project, addon graph, effective settings and realm profiles with the [actual Play session](runtime.md#selected-project-and-play). Keep windowless, live and installed results separate. |
| ECS and scheduling | Bevy [default plugins](../../engine/bevy/crates/bevy_internal/src/default_plugins.rs) supply task, time, state, transform and other services according to features. | Define tick order, stable game identities, command visibility, rollback limits and snapshot formats. Avoid a parallel ECS or custom general scheduler. |
| Multiplayer | [Role-specific networking](../../game/shared/networking/mod.rs) registers the shared [protocol](../../game/shared/networking/protocol.rs), transport and replication. The [server](../../game/server/mod.rs) hosts the Stage 1 movement session. | Verify synchronization, ownership conflicts, recovery, reconnect and network disruption through the [live session](runtime.md#first-playable-session). Keep one Replicon stack. Native input helpers, Steam transport and a Rapier prediction adapter require separate proof. |
| Steam services | The [desktop client](../../game/client/mod.rs) can enable the optional `steam` feature, owns callbacks and retains local mode if initialization fails. The [catalog](../../game/main.rs) returns first. | Test provider presence and absence, distribution rights, packaged libraries and a real session separately. Lightyear Steam transport remains disabled. Neither Workshop operation nor live account behavior follows from source. |
| Physics | [Blank startup](../../game/shared/physics/mod.rs) registers both Rapier dimensions. The [server simulation](../../game/server/simulation/mod.rs) uses the shared fixed tick. | Verify one authoritative step per active space, including startup and shutdown. Prove contacts, joints, interpolation and reconciliation independently of plugin registration. |
| Renderer | [Presentation](../../game/client/rendering/mod.rs) requests Vulkan through Bevy. The locked graph includes wgpu 31.0.1, Naga 31.0.1 and WESL 0.6.0. | Select Metal on macOS. Test adapter, swapchain, viewport, UI, materials and capture on each OS. Backend availability in [wgpu](https://wgpu.rs/) does not demonstrate a WRECKSHOP window. |
| Shaders and Solari | [Shader loading](../../engine/bevy/crates/bevy_shader/src/shader.rs) and [compilation](../../engine/bevy/crates/bevy_shader/src/shader_cache.rs) include WESL. [Solari](../../engine/bevy/crates/bevy_solari/src/lib.rs) is selected but needs explicit plugins and device features, including experimental ray queries. | Qualify host-approved shader packs on Vulkan and Metal. Keep stock lighting usable. Evaluate Solari as an optional path on qualifying devices, with fallback and performance evidence. |
| Camera, settings and developer tools | Free, pan and orbit controllers and [settings](../../engine/bevy/crates/bevy_settings/src/lib.rs) are compiled. [Host features](../../game/Cargo.toml) opt into remote and dynamic linking. Windows dynamic linking is partial. | Spawn and switch actual cameras, integrate settings groups and persistence. Test dev inspection in an explicitly enabled build. Confirm shipping defaults omit developer access and development DLL dependencies. |
| Creator diagnostics | The [pinned Bevy facilities](diagnostics.md#start-with-the-pinned-bevy-tools) include diagnostics, tracing and optional inspection. Their presence in source does not provide a WRECKSHOP debugger. | Connect a guest request to the loaded package, configuration, tick, outcome and available source. Compare typed inspection and profiling results in the editor, the CLI and an authoring guest. Mark lost or unavailable samples explicitly. |
| Scenes | [Bevy scenes](../../engine/bevy/crates/bevy_scene/src/lib.rs) provide inline composition. This pin documents a future external `.bsn` loader. [World serialization](../../engine/bevy/crates/bevy_world_serialization/src/world_asset_loader.rs) can load reflected dynamic worlds from `.scn` and `.scn.ron`. | Prototype editable round trips with a constrained component set. Add authored identity, nested overrides, migrations, streaming and durable state. Avoid a dependency on an unreleased file loader. |
| Storage and speech | WRECKSHOP selects [DuckDB](packages.md#one-database-engine) for every database role and [sherpa-onnx](packages.md#offline-speech) for both offline speech directions. | Verify offline recovery, concurrent hosted transactions and analytical load against DuckDB. Verify CPU ONNX Runtime, model terms, pack delivery and speech performance independently. |
| Navigation | Use [Landmass with Rerecast](runtime.md#character-navigation) through `bevy_landmass`, `bevy_rerecast` and `landmass_rerecast`. Rapier owns physical motion. | The plugins are absent from the current lock. Verify the patched Bevy graph, 2D mesh input, 3D baking from Bevy and Rapier geometry, multi-level routes, avoidance and collision feedback separately. |
| Terrain and textures | [FastNoise2 and FastSIMD](core.md#terrain-and-procedural-textures) are selected for versioned generation. | Verify the exact sources, build flags and CPU dispatch, graph and seed identity, seam behavior, texture and terrain consumers and stable reimport. No performance or runtime result follows from selection. |
| Data | [Shared schemas](../../game/shared/schemas/mod.rs) currently parse TOML through Serde. [Glaze is selected for qualification](core.md#platform-data) for document conversion, validation, query and performance requirements. | Verify JSON and BEVE cases, schema compatibility, actual native inputs, cold and warm costs, errors and migration before switching any consumers. Keep Bevy world serialization and the transaction store independent. |
| Imports | [glTF](../../engine/bevy/crates/bevy_gltf/src/loader/mod.rs) includes animation and extras. Enabled Bevy image formats include PNG, HDR and KTX2 with Zstd. JPEG is absent from the selected Bevy image features. Bevy audio selects Vorbis. The asset graph omits the file watcher and asset processor features. | Verify GLB embedded and external images separately. Convert unsupported sources during cooking or diagnose them. Implement metadata mapping, collider recipes and explicit reimport. Evaluate editor-only watcher and processing features. |
| UI and authoring | The standard plugins cover game UI, text, widgets, input, picking and accessibility foundations. [Feathers](../../engine/bevy/crates/bevy_feathers) and [Inspector](../../engine/bevy/crates/bevy_inspector) are outside the standard graph. The [editor](../../editor/README.md) has no Cargo target yet. | Build the standalone editor with the same Bevy pin. Use Bevy UI and Feathers for panels, Bevy cameras for the viewport and one input route for both. Verify focus, capture, play isolation and native composition. Exclude SDL3. Disable a personal helper and independently reopen, edit, cook and export its output on a clean stock installation. |
| Addons | [Worker modes](../../game/runtime/addon-worker/src/main.rs) separate validation, explicit addon checks and live exchange. The [supervisor](../../game/runtime/supervisor.rs) owns the worker process. | Check guest results against independent Bevy effects. Preserve negative cases for false guest passes and stale nonzero generations. Verify worker replacement and subsequent gameplay separately. |
| Portability | The [baseline](results/N0.md) records Windows tools and their scope. | Under the [shared tooling contract](#build-readiness), qualify native manifests, setup, guest runtimes, dynamic libraries and installations on each OS, including client, editor and dedicated server. |

Dependency figures from the `ed2064dd` snapshot predate the Steamworks subtree.
Use the [baseline](results/N0.md) and [test records](results/) for the
revisions actually checked. Source inspection confers no release verdict.

## Build readiness

**Tooling decision of 29 December 2026.** Use [`xmake ws`](../../xmake.lua)
for workspace commands on all desktop targets. Share [portable Lua modules](../../tools/pipeline/core/)
for selection, orchestration and reporting. Isolate platform operations in
independent [backends](../../tools/pipeline/backends/) for Windows x64,
Linux x64 and Apple silicon macOS. A descriptor identifies a target and
cannot establish tool availability or native support.
Use native Rust for compiled helpers and Cargo for Rust dependencies and
compilation. Reserve Python for Blender. Use JSON for shared tooling
manifests, suite definitions, inputs and results. This replaces PowerShell
and PSD1 as the common interface. Keep package contracts and historical
receipts intact.

Follow the [tooling guide](../skills/tooling.md#portable-pipeline) and [test authoring guide](../testing.md).
Verify actual registration, argument forwarding, rejected inputs, exit
status and evidence through the workspace task. Missing routes, unsupported
backends and unavailable pins stay open. Never substitute an ambient tool,
an older runner or another OS's result. All execution requires current
authority and the applicable [batch release](../team.md#repair-batch-rule).

**Baseline and discovery.** [N0](results/N0.md) records the baseline and
[N0-REG](results/N0-REG.md) records the inventory migration. Refresh affected
evidence when changing inputs. Include the six upstream pins, local patches,
lockfile, generators, license records, tools, capacity and recovery point
required by [N0](acceptance.md#native-and-guest-foundation).

Testing & Validation maintains the [expected inventory](../../tools/tests/expected.json).
Tooling & Builds reviews it. Compare layout and discovery with the reviewed
inventory. During migration to JSON, account for every original case,
selector, exclusion, required file and negative control in both directions.
Keep current and pending entries distinct. The world package and Blank are
present. The [ABI generator](abi.md#first-public-exchange) is pending.
Review [receipt fields and counts](../organization.md#receipt-fields-and-counts)
when changing a selector, subject or run claim.

1. Freeze the expected roles, packages and suites independently of discovery.
   Compare Cargo membership, manifests, realm profiles, validation definitions
   and CLI selectors with that inventory. Keep the current movement constraints
   in their own regression cases, including offline `--catalog`, all nine
   languages and independent `movement-rust` selection.
2. In temporary copies, prove a declared extra member, a different loader
   layout and a second declared suite can be discovered. Remove a required
   input, duplicate a case and request an unknown suite separately. Require
   an explicit failure with no fallback to movement. A changed input must
   invalidate its affected results while preserving unrelated evidence.
3. Extend the [expected cases](sdk-tests.md#define-the-expected-tests-first)
   with each new operation, mode, experience, tool and product. Compare
   selected and executed case IDs through Xmake. Repeat discovery on the
   installed SDK under R5 and verify at N4 and REL-01 that validation-only
   files stay out of player and server packages.
4. Check each affected dependency through the [WRECKSHOP feature that uses it](../upstreams.md#wreckshop-consumer-checks).
   Record results [under that feature](../organization.md#dependency-checks)
   with its actual configuration, an independent observation and a negative control.

- **Clean setup on main.** On each launch OS, use main with a fresh isolated data root. Exclude existing tools, outputs and local archives from lookup. If isolation is unavailable, keep the proof pending. Use the [same workspace tasks](../skills/tooling.md) with the matching backend. Run layout, locked host build and tests, catalog, worker and headless lifecycle checks. Record a warm offline rerun with existing tools separately from a cache-only bootstrap. For cache-only proof, seed only tool archives and reusable dependency caches into another empty data root on main. Run setup and the baseline offline without installed tools or build outputs, then remove a required archive in a separate fixture and check that setup names it. Windows hardware checks precede [Linux qualification](#linux-setup). See [isolated admission](../organization.md#validation-scope-and-recovery) for controller prerequisites, phase limits and reviewed helper evidence. The offline consumer cannot establish a first download from an empty data root.
- **Target evidence.** At N0 for available artifacts and at N4 for installed candidates, record the actual compiler, linker and Cargo target, OS, product role, feature set, pinned inputs and artifact identities. Inspect installed client, editor and dedicated packages independently. A windowless workspace test covers the shared harness. Check the dedicated package's dependency graph and verify that the server starts without initializing a window, graphics or audio. Windows release qualification also requires a run with no display or audio device available ([D-30](decisions.md)).
- **Stage 3 candidates.** Follow the [producer handoffs](delivery.md#development-candidates). Compare the same saved gate, SDK, templates, guest digests and effective content lock across editor Play, dedicated sessions and development exports through both launcher and standalone. Record missing paths as partial. R5 and N4 still qualify the installed release candidates.
- **Public documentation evidence.** The current `website` task checks a disposable preview. For release, retain the exact reviewed site output, packaged help and SDK examples with a manifest identifying their source revision, tool and dependency pins, and matching product artifacts. Verify guide routes, redirects, search and SDK examples from the retained copy after routine cleanup. Publication requires a separate decision.
- **Xmake coverage.** Expose each new check, cook, SDK generation, package, migration, install rehearsal, upstream comparison and rollback test through the shared [workspace task](../../xmake.lua) before calling its workflow complete. Record the exact target and option list. Keep Cargo responsible for Rust and native build ownership [unambiguous](bindings.md#module-ownership). Existing maintenance commands remain implementation references until their Xmake tasks are available.

### Role builds

The [game manifest](../../game/Cargo.toml) defines one `wreckshop` package
with `client` (default) and `server` Cargo features. The [workspace](../../Cargo.toml)
disables defaults for Bevy and both Rapier bindings. The client restores
their defaults. Engine owns the role split and Server checks the headless
dependency graph before LIVE-01.

Require `xmake ws --offline build-client` and
`xmake ws --offline build-server` with populated caches. Keep their
invocations and published binaries separate. Require
`xmake ws --offline role-graph` to check resolved dependencies.
The corresponding role subjects are
`game/platform/client` and `game/platform/server`.
The server graph forbids `bevy_render`, `bevy_winit`, `winit`, `wgpu`,
`bevy_audio`, `cpal` and editor dependencies. It may include the type-only `bevy_camera`,
`bevy_light`, `bevy_window` and `wgpu-types` when a selected library needs
them. Fail on any forbidden crate and record the resolved graph. A windowless
test does not replace this check.

**Stage 2 role separation (pending).** Give the standalone editor its own
Cargo target. Enable `bevy_feathers` there and select `bevy_inspector` only
when its panels are used. The separate `inspector` feature installs a default
overlay, so check that no second inspector consumes editor shortcuts.
Build editor, game client and headless server separately. Record the resolved
features for each role and verify they share one Bevy revision. Keep the
editor target, `bevy_feathers` and `bevy_inspector` out of shipped game and
server graphs. Keep standard Bevy UI available to the client.

Preserve the [server graph checks](../../tools/pipeline/domains/launch/graph.lua)
and their negative controls. In Stage 2 cover each editor
dependency above. Show a failing fixture for each leak and a passing clean
graph per role before accepting EDIT-01. Preserve existing headless checks.

### Required and optional tools

| Need | Tools |
| --- | --- |
| Host build, tests and worker on Windows | Xmake, the Rust toolchain and Zig, which also compiles C and C++ and supplies the archiver |
| Installed prebuilt play | No author compiler |
| Rust guest | The Wasm standard library |
| Zig guest | Zig, already required |
| C and C++ guests | WASI SDK |
| Odin and C3 guests | Their own compiler |
| AssemblyScript guest | Node, AssemblyScript, Binaryen and Long |
| Luau guest | WASI SDK, Luau source and the Luau compiler |
| C# guest | .NET SDK, the three Mono WASI packages and WASI SDK |
| Website | Node |

Require `xmake ws --offline setup` with staged inputs to honor the selected languages and
`xmake ws --offline doctor` to report every tool and fail on any missing required
or selected tool. Keep incomplete capabilities visible per backend.
This is an acceptance requirement. The [command table](../../tools/pipeline/core/commands.lua)
currently permits language selection for listing and guest work. Do not
infer selective installation from those commands. Preserve both full and
omitted-compiler evidence when qualifying setup.

**Omitted compiler.** For N1, report host build, installed prebuilt play and
each selected guest compiler separately. Omit one optional author compiler.
Host build, prebuilt play and the other guest paths must still work, and source
builds for the affected language must name the missing tool.

Require a full Git checkout and the pinned Xmake. Record versions of all
host prerequisites in N0, including the downloader and archive tools for
the selected backend. Identify missing prerequisites before setup. Verify
archive hashes before extraction. Keep the hash of every installed file
of each pinned tool. Report differences and restore the affected tool
through setup. Compare those records in both `doctor` and `target`.
Require a matching doctor result before using a build as evidence.

### Windows target

The [Windows backend](../../tools/pipeline/backends/windows/) must retain
the pinned `x86_64-pc-windows-gnullvm` target ([D-10](decisions.md)), with
no dependency on the Microsoft toolchain or GNU and no fallback target.
Link with Rust's bundled `rust-lld`. Use the [Zig shim](../../tools/windows/zig.rs)
to compile C and C++.
Set target variables only in the selected environment. Preserve the Windows
import libraries generated from Zig's definitions and every reviewed
exception for a name containing "gnu". Finished records in `results/`
retain their original toolchain names. After a build, require
`xmake ws --offline test-suite build-target` to check the installed tools, resolved crates and both
programs.

Before Stage 2, link bundled DuckDB and sherpa-onnx on the Windows target and
run one smoke call for each. Tooling & Builds leads with Engine; see
[native integration](libraries.md#native-integration). A library that does not
link or run keeps the affected work open until it is fixed.

### Build capacity

[Run receipts](../organization.md#receipt-fields-and-counts) record free space and duration. Where
sampling is enabled, the observed peak covers the output volume, including
concurrent writers. Keep unknown samples unknown. Record per-job output
growth, processor and memory use separately for clean and warm work.
Use the [disk budget checks](../team.md#build-outputs-and-release) and
[capacity rule](../team.md#build-capacity-and-acceptance) before admission.
For unmeasured jobs document the peak estimate and required free-space
floor before allocating. Replace estimates with evidence from comparable
runs. Only performance measurements require a quiet window.

### Platform boundaries

Review portable modules and all affected backends together. Verify Windows
first under the current release rules. Keep deferred platform cases registered.

- Keep shared simulation, guest APIs, asset identifiers and save formats free of OS handles, drive letters and machine paths. Resolve logical paths at the filesystem boundary. Check case consistency and relative references on Windows.
- Prefer existing Bevy or Rust services. Where native behavior differs, keep window integration, process control, filesystem operations and platform services behind small interfaces in the owning feature. Scope native dependencies and build flags to their targets. Add adapters only when needed.
- For a changed boundary, exercise the real Windows implementation and an unavailable-capability or failure case. Verify the shared caller can report the failure without changing the data contract. Use the same scenarios and expected results on each target when qualification resumes.
- Keep separate results per OS and role. A source review, simulated failure or cross-build cannot establish a native runtime pass. Carry deferred native checks into the [launch matrix](README.md#products-and-systems).

### Linux setup

Tooling & Builds implements the [Linux x64 backend](../../tools/pipeline/backends/linux/)
alongside the other backends. Defer execution until launch qualification.
Use pinned Xmake, Rust, linker, system package and guest tool manifests.
Require a verified standalone Xmake and `xmake ws --fetch setup` followed
by `xmake ws --offline doctor` on main with an empty isolated data root when online
qualification is authorized. Separately use `xmake ws --offline setup`
with only reviewed staged archives. The [Unix slot boundary](../organization.md#native-unix-slots)
covers offline setup and doctor only. Preserve separate locked Cargo inputs
and the reviewed driver for native work. Build the server and worker. Preserve the
`tools/setup/linux` receipt subject. An unpinned `cargo` from `PATH` or a
missing manifest entry fails the check. Fedora on WSL can supply CPU
evidence only. Verify native packaging and graphics on Linux hardware.

### Apple silicon setup

Keep the [macOS backend](../../tools/pipeline/backends/macos/) on the same
commands and JSON contracts. Require the approved Apple SDK and a
separately reviewed Xmake distribution. Apply the same
[Unix slot limits](../organization.md#native-unix-slots). Qualify setup, tools, arm64 packages, worker,
headless server, client and editor on Apple silicon in the
[macOS follow-up](README.md#products-and-systems). Keep Metal and
cross-play evidence separate from CPU checks.

### CI and retained candidates

[D-12](decisions.md): local builds and checks come first and supply the required
evidence. Hosted GitHub builds may run as an extra
check. A hosted pass never replaces a local result. A check that compares local
and hosted results stays open until both exist.

[D-13](decisions.md): keep unreleased builds in draft GitHub releases with a copy
on a second drive. Before N4 and REL-01, Tooling & Builds preserves each
candidate outside rolling `.data/` outputs through a planned Xmake task. Its
manifest holds file hashes, source and lock identities, resolved tools, target,
product role and features. Verify both copies against it, then build another
variant for the same target and check that the first retained candidate still
matches and installs independently. Each upload needs the user's authorization.
Preserve original guest binaries and populated fixtures across the promised
compatibility window and recheck them for V1-01 and later same-major updates.
Record each candidate's location and hashes in its durable result without
machine paths. A candidate that cannot be retrieved and verified leaves N4 or
REL-01 open.

## Moving the guest contract

EGP Technical §2 names `egp_buffer_v2`, `egp_exchange_v2`, `egp_managed_alloc_v2` and `egp_managed_load_v2`. WRECKSHOP exports `wreck_buffer` and `wreck_exchange` from the [public header](../../sdk/abi/abi.h), with version 2 in the record. The [worker's development check](../../game/runtime/addon-worker/src/check.rs) uses `wreck_managed_alloc` and `wreck_managed_load` for .NET and `wreck_load` for scripts.

[Symbol names](abi.md#symbol-names) lists every public name under [D-15](decisions.md). The version 2 records keep their bytes and meaning. No old alias remains. Port the remaining [wire tests](runtime.md#keep-the-existing-movement-abi) before the 0B-REF Rust subset passes. Grouped exchanges would need a separately agreed interface. Follow the [EGP-Wasm lessons](runtime.md#lessons-carried-from-egp-wasm) for host behavior and write that host in Rust.

The [lockfile](../../Cargo.lock) resolves Wasmtime 53.0.0-dev through the Rust worker. The [Windows guest tools](../wasm.md) include Rust 1.101.0 and Luau 0.751. EGP's comparison used Wasmtime 52.0.1, Rust 1.90.0 and Luau 0.710. Rebuild comparable inputs and measure again before assigning either performance or compatibility to this workspace.

The development check caps linear memory at one 64 KiB page for direct fixtures, 4 MiB for script fixtures and 64 MiB for managed C#. Script payloads are limited to 16 KiB and the managed payload to 4 MiB. These are fixture limits. Fuel accounting and store limits alone do not measure process memory, guarantee a response deadline or demonstrate recovery.

## Later experiments

- Compare 64, 128 and 256 metre cells on the same route. Measure time to safe arrival, frame stalls, memory, bytes and recook cost. Keep IDs and hand edits stable as terrain, procedural scattering, roads, rivers and spline junctions regenerate. Keep exclusion masks too, and include caves, wind and bridges.
- Trial the inherited 8 × 8 km terrain with a detailed 1 × 1 km region. Measure a 5,000-piece base and 500,000-piece world separately from active rigid bodies. Keep exploratory 256-player and 400–500 FPS trials separate from [the agreed yard and native frame targets](acceptance.md#performance-method).
- Defer paid distribution, cloud saves, agent workflows and automatic traversal authoring beyond the initial launch scope. Full OpenUSD interchange and the historical advanced effects program, including fluid and distance-field experiments, are outside launch and 1.0 requirements. Revisit them for a specific creator workflow.

## Boundaries for new dependencies

- Start with the checked-in engines. Preserve the [upstream update procedure](../upstreams.md), licenses, local patches and exact pins. Verify the Wasmtime subtree prefix before its first update. Avoid importing EGP's xmake pipeline, Godot module rewrite, Mono host, Jolt, bespoke ECS networking, custom render backend or editor shell.
- Retain EGP’s missing-service questions. Test Landmass and Rerecast navigation, avoidance, AI tasks, FastNoise2 and FastSIMD integration, streaming, voice codecs, DuckDB durability and concurrency, sherpa-onnx models and hosted services against real creator stories. Prefer existing Bevy facilities and small adapters. Document alternatives and costs before adding native dependencies.
- For Linux, start with [Bevy's native requirements](../../engine/bevy/docs/linux_dependencies.md), build the dedicated target without a display, then test Wayland and X11 presentation, inputs, sound and Vulkan as supported. For Apple silicon macOS, verify native tools, Metal, packaging, the worker in a signed application and an independent server without graphical initialization. Check upstream [Bevy setup](https://bevy.org/learn/quick-start/getting-started/setup/) and [Wasmtime platform tiers](https://docs.wasmtime.dev/stability-platform-support.html) when selecting targets. Each native artifact still needs its own test.
- Keep the engine's job system and a bounded worker pool. Compare actual CPU, memory, scheduling and interprocess costs before optimizing. Record what needs a platform service, what belongs in a reusable package, and what the engine already provides.
