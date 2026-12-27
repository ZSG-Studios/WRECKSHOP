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
| Custom C++ UI for every surface | Use Bevy UI for players and a standalone native Rust editor with GPUI Community Edition, Bevy viewport and input. |
| Native C++ editor extensions | Keep commands, panels, inspectors, gizmos, document edits, imports and diagnostic tools. Run every creator extension as a locally activated Wasm guest, including C++ compiled to Wasm. Use [editor-only operations on the common public C ABI](abi.md#authoring-and-gameplay-operations). Exclude creator DLLs, direct Bevy links and native API mirrors. |
| Slang embedded in Wasm and Vulkan on both targets | WESL assets beside Wasm, through Bevy/wgpu. Add Metal for macOS. Keep independent admission, device budgets, protected surfaces, native resolution and visual comparisons. |
| Eight guest languages with three priority SDKs | Retain all eleven WRECKSHOP fixtures. Rust goes first for live movement. C++, managed C# and Luau prove independent tool, sensor and alarm interoperability. Qualify each supported operation in every language and applicable context, including authoring. |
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

Reproduce the Windows normal-dependency view after [setup](../../README.md#windows-x64). Keep Cargo's default deduplication. Count unique first-level folders below `engine/bevy/crates/` found in the resolved local paths. Count nested macro crates under their parent folder. A feature list, a source directory, a plugin registration and observed behavior are four different things.

```powershell
.\tools\upstream.ps1 | Format-List
.\tools\cargo.ps1 tree --locked --offline -p wreckshop --prefix none --format '{p}|{f}' --edges normal
.\tools\cargo.ps1 tree --locked --offline -p wreckshop --all-features --prefix none --format '{p}|{f}' --edges normal
.\tools\cargo.ps1 tree --locked --offline -p wreckshop-worker --prefix none --format '{p}|{f}' --edges normal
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
| Startup and catalog | [main](../../game/main.rs) opens a window or calls the [embedded catalog](../../game/runtime/addon-host/mod.rs) and exits. The catalog lists eleven movement packages and one experience. Its validation requires the literal ID `movement` and a nonempty addon list. The smoke test advances a minimal app twice and counts physics contexts. | Keep fixture assertions in tests and generalize selection. A blank experience must load without any Sandbox data. Compare the selected project, addon graph, effective settings and realm profiles with the [actual Play session](runtime.md#selected-project-and-play). Separate windowless tests from real sessions and packaged dedicated servers. |
| ECS and scheduling | Bevy [default plugins](../../engine/bevy/crates/bevy_internal/src/default_plugins.rs) supply task, time, state, transform and other services according to features. | Define tick order, stable game identities, command visibility, rollback limits and snapshot formats. Avoid a parallel ECS or custom general scheduler. |
| Multiplayer | [Both roles](../../game/shared/networking/mod.rs) register Lightyear 0.31.0 plugins. Selected features include UDP, netcode, prediction, interpolation and replication. The [shared plugin](../../engine/lightyear/crates/core/lightyear/src/shared.rs) installs the Replicon backend (0.45.11). | Start explicit endpoints, define messages, entity and component replication, input routing, relevance and correction. No session or gameplay protocol exists. No second Replicon stack. Native input helpers, Steam transport and a Rapier prediction adapter are not established by this graph. |
| Steam services | The [desktop client](../../game/client/mod.rs) can enable the optional `steam` feature, owns callbacks and retains local mode if initialization fails. The [catalog](../../game/main.rs) returns first. | Test provider presence and absence, distribution rights, packaged libraries and a real session separately. Lightyear Steam transport remains disabled. Neither Workshop operation nor live account behavior follows from source. |
| Physics | [Both dimensions](../../game/shared/physics/mod.rs) register bindings 0.37.0 to Rapier 0.36.1. The [plugin](../../engine/rapier/bindings/bevy_rapier/src/plugin/plugin.rs) normally runs in PostUpdate. The [timestep](../../engine/rapier/bindings/bevy_rapier/src/plugin/configuration.rs) defaults to variable. Lightyear [server](../../engine/lightyear/crates/core/lightyear/src/server.rs) and [client](../../engine/lightyear/crates/core/lightyear/src/client.rs) default to 60 Hz. | Configure the same fixed clock and one authoritative physics step. Prove contacts, joints, interpolation and reconciliation. Lightyear's [optional physics features](../../engine/lightyear/crates/core/lightyear/Cargo.toml) include Avian. Keep Rapier and test the bridge explicitly. |
| Renderer | [Presentation](../../game/client/rendering/mod.rs) requests Vulkan through Bevy. The locked graph includes wgpu 31.0.1, Naga 31.0.1 and WESL 0.6.0. | Select Metal on macOS. Test adapter, swapchain, viewport, UI, materials and capture on each OS. Backend availability in [wgpu](https://wgpu.rs/) does not demonstrate a WRECKSHOP window. |
| Shaders and Solari | [Shader loading](../../engine/bevy/crates/bevy_shader/src/shader.rs) and [compilation](../../engine/bevy/crates/bevy_shader/src/shader_cache.rs) include WESL. [Solari](../../engine/bevy/crates/bevy_solari/src/lib.rs) is selected but needs explicit plugins and device features, including experimental ray queries. | Qualify host-approved shader packs on Vulkan and Metal. Keep stock lighting usable. Evaluate Solari as an optional path on qualifying devices, with fallback and performance evidence. |
| Camera, settings and developer tools | Free, pan and orbit controllers and [settings](../../engine/bevy/crates/bevy_settings/src/lib.rs) are compiled. [Host features](../../game/Cargo.toml) opt into remote and dynamic linking. Windows dynamic linking is partial. | Spawn and switch actual cameras, integrate settings groups and persistence. Test dev inspection in an explicitly enabled build. Confirm shipping defaults omit developer access and development DLL dependencies. |
| Creator diagnostics | The [pinned Bevy facilities](diagnostics.md#start-with-the-pinned-bevy-tools) include diagnostics, tracing and optional inspection. Their presence in source does not provide a WRECKSHOP debugger. | Connect a guest request to the loaded package, configuration, tick, outcome and available source. Compare typed inspection and profiling results in GPUI, the CLI and an authoring guest. Mark lost or unavailable samples explicitly. |
| Scenes | [Bevy scenes](../../engine/bevy/crates/bevy_scene/src/lib.rs) provide inline composition. This pin documents a future external `.bsn` loader. [World serialization](../../engine/bevy/crates/bevy_world_serialization/src/world_asset_loader.rs) can load reflected dynamic worlds from `.scn` and `.scn.ron`. | Prototype editable round trips with a constrained component set. Add authored identity, nested overrides, migrations, streaming and durable state. Avoid a dependency on an unreleased file loader. |
| Storage and speech | WRECKSHOP selects [DuckDB](packages.md#one-database-engine) for every database role and [sherpa-onnx](packages.md#offline-speech) for both offline speech directions. | Verify offline recovery, concurrent hosted transactions and analytical load against DuckDB. Verify CPU ONNX Runtime, model terms, pack delivery and speech performance independently. |
| Navigation | Use [Landmass with Rerecast](runtime.md#character-navigation) through `bevy_landmass`, `bevy_rerecast` and `landmass_rerecast`. Rapier owns physical motion. | The plugins are absent from the current lock. Verify the patched Bevy graph, 2D mesh input, 3D baking from Bevy and Rapier geometry, multi-level routes, avoidance and collision feedback separately. |
| Terrain and textures | [FastNoise2 and FastSIMD](core.md#terrain-and-procedural-textures) are selected for versioned generation. | Verify the exact sources, build flags and CPU dispatch, graph and seed identity, seam behavior, texture and terrain consumers and stable reimport. No performance or runtime result follows from selection. |
| Data | [Shared schemas](../../game/shared/schemas/mod.rs) currently parse TOML through Serde. [Glaze is selected for qualification](core.md#platform-data) for document conversion, validation, query and performance requirements. | Verify JSON and BEVE cases, schema compatibility, actual native inputs, cold and warm costs, errors and migration before switching any consumers. Keep Bevy world serialization and the transaction store independent. |
| Imports | [glTF](../../engine/bevy/crates/bevy_gltf/src/loader/mod.rs) includes animation and extras. Enabled Bevy image formats include PNG, HDR and KTX2 with Zstd. JPEG is absent from the selected Bevy image features. Bevy audio selects Vorbis. The asset graph omits the file watcher and asset processor features. | Verify GLB embedded and external images separately. Convert unsupported sources during cooking or diagnose them. Implement metadata mapping, collider recipes and explicit reimport. Evaluate editor-only watcher and processing features. |
| UI and authoring | The standard plugins cover game UI, text, widgets, input, picking and accessibility foundations. [Feathers](../../engine/bevy/crates/bevy_feathers) and [Inspector](../../engine/bevy/crates/bevy_inspector) are outside the standard graph. The [editor](../../editor/README.md) has no Cargo target yet. | Keep Bevy UI in game. Integrate GPUI Community Edition with a Bevy viewport and Bevy input in the native Rust editor. Verify focus, capture, play isolation and native composition. Exclude SDL3. Disable a personal helper and independently reopen, edit, cook and export its output on a clean stock installation. |
| Addons | [Worker main](../../game/runtime/addon-worker/src/main.rs) validates up to 64 MiB from stdin without execution. [Explicit checks](../../game/runtime/addon-worker/src/check.rs) instantiate guests and test known movement cases. [Bindings](../../game/runtime/bindings/mod.rs) currently define a record and byte count. | Add live exchange, supervision, capability decisions and a commit boundary. Compare guest assertions with independent checks of actual Bevy effects. A false guest pass must fail the case. A rejected zero generation cannot prove rejection of a superseded nonzero generation. A later valid request cannot demonstrate process recovery. |
| Portability | [Workspace setup](../../tools/workspace.ps1) has Windows pins. [Launcher](../../tools/wreckshop.ps1) dispatches Windows setup and rejects non-Windows addon runs. | Add native tool manifests, setup and checks for Linux first, then Apple silicon macOS clients, editor and dedicated servers. Verify actual guest runtimes, dynamic libraries and installations. |

The dependency figures above come from the `ed2064dd` baseline, before the Steamworks subtree was added. No current tree has a recorded build, gameplay, GPU, Linux, Mac or clean-release result. N0 records the first baseline.

## Build readiness

The current [portable Xmake entry point](../../tools/xmake.ps1) and tool catalog target Windows x64. On Linux the [Cargo wrapper](../../tools/cargo.ps1) uses `cargo` from `PATH`, and the [launcher](../../tools/wreckshop.ps1) rejects non-Windows addon builds and checks. These paths leave Linux bootstrap and addon qualification open.

**N0 records the available baseline.** Inventory the current checkout,
tools, pins and actual artifacts for each target. Record missing products,
entry points and expected differences. Reproduce current paths where
available. The following clean-clone and target checks expand as each
runner and product lands. Future templates and installs remain open.

Write the baseline to the [durable result](../organization.md#durable-results)
`markdowns/plan/results/N0.md`. Include the six pins,
[local patches](../upstreams.md#local-patches), lockfile, generators, features,
licenses, tool and host tool versions, [build capacity](#build-capacity),
expected differences and recovery point required by the
[N0 row](acceptance.md#native-and-guest-foundation).

**N0-REG precedes workspace, loader and fixture changes.** The current
[layout checks](../../tools/tests/layout.ps1) require exactly two Cargo
members, an embedded movement definition and a literal language list.
The [builder](../../tools/addons/build.ps1) checks movement-specific
manifests and suite names. Generalize these checks first.

Testing & Validation writes the expected inventory to the planned
`tools/tests/expected.psd1`. Tooling & Builds reviews it. Migrate every
hard-coded site below and keep its movement case as a regression.

| Site | Fixed assumption to remove |
| --- | --- |
| [layout.ps1](../../tools/tests/layout.ps1) | Two Cargo members, fixed file and source lists, the language list and the movement experience text |
| [build.ps1](../../tools/addons/build.ps1) | `movement` subjects, package metadata, suite name and version |
| [dotnet/build.ps1](../../tools/addons/dotnet/build.ps1) | Movement assembly names in the managed payload |
| [wreckshop.ps1](../../tools/wreckshop.ps1) | `movement-<language>` selection and subjects, `--workspace` only builds and no role or package selector |
| [retention.ps1](../../tools/retention.ps1) | Fixed subject allow list, which skips new addon types, experiences and roles |
| [runs.ps1](../../tools/runs.ps1) | Run names tested for but not [claimed atomically](../organization.md#run-history) |
| [run-history.ps1](../../tools/tests/run-history.ps1) | No new-subject or concurrent-launch case |
| [xmake.lua](../../xmake.lua) | Fixed command list without [Stage 0 selectors](../organization.md#stage-0-runs) |
| [Addon host](../../game/runtime/addon-host/mod.rs) | Embedded movement definitions, required ID and nonempty addon list. Change this loader after its checks migrate. |

The inventory includes the planned `wreckshop-world` member, later the
`tools/abi/` [generator](abi.md#first-public-exchange) crate, the
`experiences/blank/` package, both role builds and every Stage 0 subject. Add
the [receipt fields and counts](../organization.md#receipt-fields-and-counts)
in the same migration.

1. Freeze the expected roles, packages and suites independently of discovery.
   Compare Cargo membership, manifests, realm profiles, validation definitions
   and CLI selectors with that inventory. Keep the current movement constraints
   in their own regression cases, including offline `--catalog`, all eleven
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
4. Track the [whole Bevy engine](../organization.md#native-bevy-core)
   independently under `engine/bevy/core`. Root workspace tests cannot
   qualify the vendored engine.

- **Clean-clone proof.** On each launch OS, use a full clone with empty `.data/` and no `old/`. Use the [documented Windows launcher](../wasm.md), with the [planned Linux setup](#linux-setup) on Linux. Run layout, locked host build and tests, catalog, worker and headless lifecycle checks. Record a warm offline rerun with existing tools separately from a cache-only bootstrap. For cache-only proof, seed only tool archives and reusable dependency caches into another clean clone. Run setup and the baseline offline without installed tools or build outputs, then remove a required archive in a separate fixture and check that setup names it. Windows hardware checks precede Linux CPU and headless checks. Fedora on WSL can exercise Linux CPU jobs. Qualify native Linux packaging and graphics on target hardware before launch.
- **Target evidence.** At N0 for available artifacts and at N4 for installed candidates, record the actual compiler, linker and Cargo target, OS, product role, feature set, pinned inputs and artifact identities. Inspect installed client, editor and dedicated packages independently. A windowless workspace test covers the shared harness. The dedicated package needs its own startup and dependency check without display or GPU.
- **Stage 3 candidates.** Follow the [producer handoffs](delivery.md#development-candidates). Compare the same saved gate, SDK, templates, guest digests and effective content lock across editor Play, dedicated sessions and development exports through both launcher and standalone. Record missing paths as partial. R5 and N4 still qualify the installed release candidates.
- **Public documentation evidence.** The current `website` task checks a disposable preview. For release, retain the exact reviewed site output, packaged help and SDK examples with a manifest identifying their source revision, tool and dependency pins, and matching product artifacts. Verify guide routes, redirects, search and SDK examples from the retained copy after routine cleanup. Publication requires a separate decision.
- **Xmake coverage.** Expose each new check, cook, SDK generation, package, migration, install rehearsal, upstream comparison and rollback test through the shared [workspace task](../../xmake.lua) before calling its workflow complete. Record the exact target and option list. Keep Cargo responsible for Rust and native build ownership [unambiguous](bindings.md#module-ownership). Existing maintenance commands remain implementation references until their Xmake tasks are available.

### Role builds

The current build has one `wreckshop` binary with default Bevy features. The
plan keeps one `wreckshop` package with `client` (default) and `server` Cargo
features. Engine owns the manifest split: turn off the workspace defaults for
Bevy and both Rapier bindings and name each role's features. Server owns the
dependency graph check. Both precede LIVE-01.

Build each role in its own invocation, because one invocation merges features.
Tooling & Builds adds these planned launcher builds under the
`game/platform/client` and `game/platform/server` subjects:

```text
cargo build --locked -p wreckshop
cargo build --locked -p wreckshop --no-default-features --features server
```

The server graph forbids `bevy_render`, `bevy_winit`, `winit`, `wgpu`,
`bevy_audio`, `cpal` and GPUI. It may include the type-only `bevy_camera`,
`bevy_light`, `bevy_window` and `wgpu-types` when a selected library needs
them. Fail on any forbidden crate and record the resolved graph. A windowless
test does not replace this check.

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
| JavaScript and TypeScript guests | WASI SDK and QuickJS source, plus the TypeScript compiler for TypeScript |
| Luau guest | WASI SDK, Luau source and the Luau compiler |
| C# guest | .NET SDK, the three Mono WASI packages, WASI SDK and Node |
| Website | Node |

Setup currently installs the whole catalog, and doctor stops at the first
missing package. Planned setup selects languages. Planned doctor reports every
tool and fails for a missing required or selected tool.

**Omitted compiler.** For N1, report host build, installed prebuilt play and
each selected guest compiler separately. Omit one optional author compiler.
Host build, prebuilt play and the other guest paths must still work, and source
builds for the affected language must name the missing tool.

Setup also relies on host tools it does not provision: PowerShell 7.2 or later,
Git with a full clone, and the Windows `curl.exe` and `tar.exe`. Record their
versions in N0 and name a missing one before setup starts. Archive hashes are
checked before extraction. Setup records the hash of every installed file of
every pinned tool, prints any difference and reinstalls that tool. Doctor and
the `target` check compare the same records. A build does not, so run doctor
before a build used as evidence.

### Windows target

[rust.psd1](../../tools/windows/rust.psd1) pins `x86_64-pc-windows-gnullvm`
([D-10](decisions.md)), with neither the Microsoft toolchain nor GNU. Rust's
bundled `rust-lld` links it. The [Zig shim](../../tools/windows/zig.rs) compiles C
and C++ through the [target variables](../../tools/workspace.ps1). Setup makes the
few missing Windows import libraries from Zig's definitions.
[gnu-names.psd1](../../tools/windows/gnu-names.psd1) lists each name that still
contains "gnu" and why it stays. There is no fallback target. After a build, run
`.\tools\xmake.ps1 target` to check the installed tools, the resolved crates and
both programs.

Before Stage 2, link GPUI, bundled DuckDB and sherpa-onnx on the new target and
run one smoke call for each. Tooling & Builds leads with Engine; see
[native integration](libraries.md#native-integration). A library that does not
link or run keeps the affected work open until it is fixed.

### Build capacity

No current tool records capacity. For each heavy job, record free bytes on the
output volume, peak added bytes under `.data/`, duration, processor count and
memory, separately for clean and warm runs. Record installed tool, cache and
build sizes in N0. Apply the [capacity rule](../team.md#build-capacity-and-acceptance)
before a heavy job. Until a job has a measured peak, the proposed starting
point is 100 GB free.

### Linux setup

Tooling & Builds delivers this planned step before the Linux CPU and headless
checks that follow Stage 1. Provision pinned Xmake and PowerShell, then add
Linux dispatch for the Rust, linker, system package and guest tool manifests.
The entry is `xmake ws setup` followed by `xmake ws doctor`. Build the server
and worker with receipts under `tools/setup/linux`. The step passes on a clean
clone with an empty `.data/`. An unpinned `cargo` from `PATH` or a missing
manifest entry fails it. Fedora on WSL can serve these CPU checks. Native
graphics remain unverified.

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

EGP Technical §2 names `egp_buffer_v2`, `egp_exchange_v2`, `egp_managed_alloc_v2` and `egp_managed_load_v2`. Current code uses `egp_buffer` and `egp_exchange` in the [public header](../../sdk/abi/abi.h), with version 2 in the record. The [worker's development check](../../game/runtime/addon-worker/src/check.rs) uses `egp_managed_alloc` and `egp_managed_load` for .NET and `egp_load` for scripts.

[D-15](decisions.md) replaces the prefix. Exports become `wreck_buffer`, `wreck_exchange`, `wreck_load`, `wreck_managed_alloc`, `wreck_managed_load`, `wreck_managed_proof`, `wreck_managed_features` and `wreck_managed_ticks`. C constants become `WRECK_*`, C# names `Wreck.*` and the managed bundle tag `EGPD` becomes `WRKD`. The version 2 records keep their bytes and meaning. Shared changes header, host, worker, guests and tests in one step after N0-REG and before the 0B-REF Rust subset. Rebuild every guest and leave no old alias. Port the [wire tests](runtime.md#keep-the-existing-movement-abi) with the rename. Grouped exchanges would need a separately agreed interface. Follow the [EGP-Wasm lessons](runtime.md#lessons-carried-from-egp-wasm) for host behavior and write that host in Rust.

The [lockfile](../../Cargo.lock) resolves Wasmtime 53.0.0-dev through the Rust worker. The [Windows guest tools](../wasm.md) include Rust 1.101.0, Luau 0.751 and TypeScript 7.1.2. EGP's comparison used Wasmtime 52.0.1, Rust 1.90.0, Luau 0.710 and TypeScript 5.9.3. Rebuild comparable inputs and measure again before assigning either performance or compatibility to this workspace.

The development check caps linear memory at 4 MiB for direct and script fixtures and 64 MiB for managed C#. Script payloads are limited to 16 KiB and the managed payload to 4 MiB. These are fixture limits. Fuel accounting and store limits alone do not measure process memory, guarantee a response deadline or demonstrate recovery.

## Later experiments

- Compare 64, 128 and 256 metre cells on the same route. Measure time to safe arrival, frame stalls, memory, bytes and recook cost. Keep IDs and hand edits stable as terrain, procedural scattering, roads, rivers and spline junctions regenerate. Keep exclusion masks too, and include caves, wind and bridges.
- Trial the inherited 8 × 8 km terrain with a detailed 1 × 1 km region. Measure a 5,000-piece base and 500,000-piece world separately from active rigid bodies. Keep exploratory 256-player and 400–500 FPS trials separate from [the agreed yard and native frame targets](acceptance.md#performance-method).
- Defer paid distribution, cloud saves, agent workflows and automatic traversal authoring beyond the initial launch scope. Full OpenUSD interchange and the historical advanced effects program, including fluid and distance-field experiments, are outside launch and 1.0 requirements. Revisit them for a specific creator workflow.

## Boundaries for new dependencies

- Start with the checked-in engines. Preserve the [upstream update procedure](../upstreams.md), licenses, local patches and exact pins. Verify the Wasmtime subtree prefix before its first update. Avoid importing EGP's xmake pipeline, Godot module rewrite, Mono host, Jolt, bespoke ECS networking, custom render backend or editor shell.
- Retain EGP’s missing-service questions. Test Landmass and Rerecast navigation, avoidance, AI tasks, FastNoise2 and FastSIMD integration, streaming, voice codecs, DuckDB durability and concurrency, sherpa-onnx models and hosted services against real creator stories. Prefer existing Bevy facilities and small adapters. Document alternatives and costs before adding native dependencies.
- For Linux, start with [Bevy's native requirements](../../engine/bevy/docs/linux_dependencies.md), build the dedicated target without a display, then test Wayland and X11 presentation, inputs, sound and Vulkan as supported. For Apple silicon macOS, verify native tools, Metal, packaging, the worker in a signed application and an independent server without graphical initialization. Check upstream [Bevy setup](https://bevy.org/learn/quick-start/getting-started/setup/) and [Wasmtime platform tiers](https://docs.wasmtime.dev/stability-platform-support.html) when selecting targets. Each native artifact still needs its own test.
- Keep the engine's job system and a bounded worker pool. Compare actual CPU, memory, scheduling and interprocess costs before optimizing. Record what needs a platform service, what belongs in a reusable package, and what the engine already provides.
