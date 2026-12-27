# WRECKSHOP engine and platform plan

**27 December 2026 · Planning baseline** · [Core game](core.md) · [Source audit](audit.md) · [Multiplayer and addons](runtime.md) · [Editor and content](editor.md) · [Packages and operations](packages.md) · [Acceptance](acceptance.md)

[Full EGP review](coverage/README.md) · [Fixture and validation decisions](coverage/fixtures.md) · [Library choices and trials](libraries.md) · [Rust and Bevy integration](bindings.md) · [Wasm C ABI and creator bindings](abi.md)

Build a multiplayer game platform around Bevy. The [core game](core.md) gives creators reusable tools and services. **Sandbox is an independent experience**, built like an addon through the same public SDK as any other game. A creator can start from a blank mode, publish a reusable tool or make a full experience without installing Sandbox.

**Where we are** — The current application can inspect one checked-in experience and eleven addon packages. It registers the multiplayer and physics plugins. The worker can run explicit fixture checks separately. Connecting them in a playable session is the next engineering milestone.

**Next proof** — Run one authoritative host and two separate graphical clients in [movement](../../experiences/movement/experience.toml). The existing [Rust addon](../../addons/rust/movement) must cause a shared Rapier object to move through the live Wasmtime worker. Both clients must see the same result. Grant denial, stale handles, a bad batch and a worker failure must leave the world consistent. Then build a hinged gate with an independent sensor and alarm.

## What governs this plan

1. The current WRECKSHOP decisions below take precedence. The [organization rules](../organization.md) and [agent guide](../../AGENTS.md) govern how work is done.
2. Use the [EGP review](audit.md#source-record) as a checklist of player needs, creator workflows and failure cases. Prefer the [native Bevy design](core.md#native-bevy-design). Reconsider each inherited approach against the pinned stack. Keep EGP's internal APIs, library choices, old milestone order, staff assignments, permissions and test verdicts in EGP.
3. Validate proposed implementation details against the pinned code. Qualify the selected integrations below. For remaining choices, follow the [selection order](libraries.md#selection-order) starting with Bevy’s exposed tools and optional features, then Rust options and narrowly scoped native integrations. Before adopting a dependency, demonstrate the gap it fills, test the integration, estimate maintenance costs and verify redistribution terms. Record the choice and evidence in the owning document.
4. [Current setup](../../README.md) describes what can run today. The roadmap records intended outcomes. No milestone passes by appearing here.

## Confirmed scope

| Decision | WRECKSHOP direction |
| --- | --- |
| Engine | Keep Bevy's ECS, schedules, assets, scenes, transforms, input, game UI, animation, audio and rendering. Use Rapier 2D and 3D for physics and Lightyear with its Replicon backend for multiplayer. |
| Core game | The native Rust platform loader in `game/` is the sole gameplay integration with Bevy and its libraries. Keep engine sources in `engine/` and public contracts in `sdk/`. The server controls shared effects. |
| [Gameplay boundary](core.md#wasm-gameplay-boundary) | Run all executable experience, game mode and addon logic as Wasm guests, including Sandbox and every first-party project. Use the same versioned public C ABI in editor play, clients and servers. Only data, assets and WESL are non-gameplay payloads outside Wasm. |
| [Module ownership](bindings.md#module-ownership) | Verify bindings, assign one independently removable Rust owner per feature and prove its implementation through an existing Bevy plugin or thin adapter. Expose missing reusable gameplay capabilities through the public Wasm C ABI. Keep one implementation per job. Pure tooling functions need no plugin. |
| Steam | The [optional desktop integration](../upstreams.md#steamworks-compatibility) initializes client services and handles callbacks. Workshop, verified online identity and any future transport choice require independent evidence. Preserve Steam-free local play. |
| Sandbox | Build `experiences/sandbox/` as a separate, replaceable package with ordinary realm profiles, permissions and tests. Its gameplay, assets and chosen tools stay out of the core. |
| Fair play | Provide [WRECKSHOP-owned anti-cheat](core.md#fair-play) across desktop, mobile and headless hosting. Keep detection separate from server authority, preserve legitimate mods and offline use, and require no outside detection provider. |
| Creators | Deliver a [standalone native Rust editor](../../editor/README.md) in `editor/`. GPUI Community Edition owns the desktop UI. Bevy crates handle the viewport and gameplay input. Keep Bevy UI in the game and leave SDL3 out. |
| First content | Blender via glTF or GLB, with textures, materials, audio, colliders and scene metadata. Use native Bevy capabilities first and add focused import and validation steps. |
| Database | Use [DuckDB](packages.md#one-database-engine) as the single database for all offline, analytical and hosted roles. Separate stores and deployment modes as needed. Qualify recovery and concurrent transactions on the actual workloads. |
| Speech | Use [sherpa-onnx](packages.md#offline-speech) for offline recognition and text-to-speech. Qualify the inference runtime, model packs, rights and measured results separately. |
| Terrain and textures | Use [FastNoise2 with FastSIMD](core.md#terrain-and-procedural-textures) for terrain and procedural textures. Preserve versioned recipes and edited cells. |
| Navigation | Use [Landmass and Rerecast](runtime.md#character-navigation) through the existing Bevy plugins. Supply 2D mesh input independently of the multi-level 3D bake. Landmass handles routes and avoidance. Rapier resolves physical movement. |
| Platform data | [Glaze](core.md#platform-data) is selected for qualification, including typed records, validation, queries and performance. Preserve the existing manifest workflow until equivalent behavior and a compatible migration are proven. |
| [Creator bindings](abi.md) | Support all [eleven languages](../../sdk/languages/README.md). Generate idiomatic, typed calls from one definition per feature. Test discoverability, equivalent results and measured overhead. Start live play with the Rust movement guest compiled to Wasm. Preserve private Wasmtime instances and typed host services. |
| Scale | Target 128 players at a 60 Hz simulation rate and native 2560 × 1440 at 144 Hz. Treat these as **stretch targets** until measurements justify a release guarantee. Report normal play and the crowded yard separately. |

## Product goals carried forward

- Start from an empty experience. Let authors select or replace their own tools and providers. Prove cross-game reuse early with a course and puzzle room.
- Start with offline local packages. Integrate Steam Workshop next for free games, modes, addons and profile collections. Keep direct hosting, private sharing and independently runnable standalone exports. Ship a launcher, local profile manager and updater. See [distribution](packages.md#distribution).
- Keep multiplayer opt-in by component. Use the same authoritative rules for solo, listen and dedicated play. Preserve offline saves, undo, migration, reconnect and all four [listen-host policies](packages.md#hosting-and-community).
- Carry forward the full creator journey, including templates, nested prefabs, shared CLI, built-in Git, separately trusted native editor tools, isolated previews and packaging. Include accessibility, social features, moderated voice and text, and offline English speech. Track public launch and stable 1.0 separately.

These are planning defaults drawn from EGP. Unselected providers, limits and SDK names remain proposals. The confirmed integrations above still require qualification. The [audit](audit.md#where-wreckshop-differs) records the deliberate changes. Product work does not depend on the archive.

## Products and systems

**Current test order.** Windows first, including the only hardware GPU checks in this phase. Linux CPU and headless tests follow immediately. Defer all other wgpu and GPU checks. Linux software Vulkan is unnecessary in this phase. Linux graphics and later platforms remain unverified until exercised. This testing order leaves the release requirements intact.

| Native target | Client | Standalone editor | Dedicated server | Validation order |
| --- | --- | --- | --- | --- |
| Windows | Bevy/wgpu Vulkan | Vulkan viewport | Headless | First, using the existing Windows x64 toolchain |
| Linux | Bevy/wgpu Vulkan | Vulkan viewport | Headless | CPU and headless immediately after Windows. Native graphics qualification still required before Linux release. |
| macOS on Apple silicon | Bevy/wgpu Metal | Metal viewport | Headless | Required after initial launch. Qualify arm64 packages on Mac hardware. |
| Android | Required after launch with full addon parity | Uncommitted | Uncommitted | Separate native build, runtime and store decisions. No launch date set. |
| iOS | Required after launch with full addon parity | Uncommitted | Uncommitted | Separate native build, runtime and store decisions. No launch date set. |

**Initial launch covers Windows and Linux.** Apple silicon macOS, Android and iOS are required follow-ups with no dates set. They do not gate the first release. Today's tooling is Windows x64 first and the windowed entry point forces Vulkan. Qualify OS versions, CPU architectures, driver minima, display configurations and installation requirements with native packages. Test the four Windows and Linux client/server pairs for initial launch. At the Mac release, complete all nine desktop client and server OS combinations, including Windows and Linux clients joining a Mac server. A listen host can run local simulation inside a graphical product independently of dedicated server packaging.

[Android and iOS](acceptance.md#mobile-client-parity) must run the same packages and client behavior across all eleven languages. A missing operation or protection blocks that platform. Evaluate build feasibility, native execution and distribution separately. Mobile clients add six client-to-desktop-server combinations to the compatibility matrix.

## Delivery order

Use [Check order and owners](delivery.md) for prerequisites, functional checks and candidate retests. Plan Linux setup, the [editor viewport proof](editor.md#first-viewport) and the local package format alongside movement. The first session can run without the editor, public services, shader packs or a multi-language live port. Exercise import, shader, update and rollback failures as each path becomes available.

| Stage | Dependencies and work | Evidence to advance |
| --- | --- | --- |
| 0 · Establish the baseline | Pin source and features. N0 inventories only available artifacts and records what is missing. Compose role-specific Bevy apps, generalize experience selection and start the [world and ABI checks](runtime.md#before-the-first-session). | An empty experience starts and exits with Sandbox absent. Record Windows and Linux prerequisites and results separately. Require headless lifecycle and worker checks on each system claimed. |
| 1 · First playable | Run the Windows [movement session](runtime.md#first-playable-session) with one host, one worker and two graphical clients. Begin R4 with this limited case. | A visible object moves only on accepted Rust guest intent. Both clients converge after faults and a late join. Record Linux CPU and headless results separately. Full network and platform qualification follow. |
| 2 · Build together | First test the C++ tool, C# sensor and Luau alarm independently through Wasm. Use minimal Sandbox and blank-mode fixtures built with the ordinary SDK for partial construction checks. Try the first [Blender round trip](editor.md#first-import) and a local install without Steam. | Two builders grab, rotate, freeze, weld, hinge, undo and reopen a saved gate. Replace the tool and drive the alarm from the sensor. Check local profile restart and recovery. Record early offline speech and host transfer trials. |
| 3 · Open the platform | Develop the editor and CLI. Complete functional checks N1, 0B-REF, N2, R1, R2, R3 and R4 on available products. Test R4 at supported load independently of the 128-builder trial. Close local PLAY-01 after PROFILE-01, then start Workshop with a collection for PROFILE-02. After PLAY-01, R4 and STORE-01, complete PLAY-02 then PLAY-03 in editor preview, dedicated play and packaged development builds. | [Switch experiences](core.md#make-the-separation-testable) on the same binaries. Verify the gate and blank mode. Reuse a sensor in three experiences and race logic in two. A clean SDK builds and shares an original map and configurable addon. Record conformance for all eleven SDKs. |
| 4 · Operate worlds | Retest construction checkpoints at supported load and close STORE-02 before STORE-03. Run COMPAT-01 fixtures before PLAY-04. Finish functional OPS-03 after PROFILE-02. Complete PLAY-05 after PLAY-04, OPS-01 through OPS-03, PROFILE-03 and STORE-03. | Verify saves, migrations, discovery, identity, administration, communications, offline English speech, moderation, launcher and standalone delivery. Test offline, LAN, direct and online play separately. Interrupted joins, updates and host transfers recover without duplicating acknowledged work. |
| 5 · Qualify launch | Test matched Windows and Linux client, editor and dedicated server candidates. After S3–S5, REL-01 requires packaged retests of OPS-03 then PLAY-05, including rollback. Repeat all applicable [launch checks](acceptance.md) on final artifacts. | Every applicable mandatory check must pass. Record minimum hardware, measured limits and any narrower scope for labeled tests. Report [server, normal client and yard client results](acceptance.md#performance-method) separately, including every missed or unavailable 128-builder or 144 Hz stretch result. |
| 6 · Designate 1.0 | Maintain compatibility fixtures from the first versioned packages. Freeze supported contracts only after migration, recovery and independent consumer evidence. | The oldest supported projects, packages and populated saves upgrade on copies. Last supported pre-1.0 guest binaries still run unchanged. Publish supported ranges and deprecations. |

## What to implement first

1. Separate the [embedded movement fixture](../../game/runtime/addon-host/mod.rs) from the general experience loader. Keep `--catalog` offline. Resolve a blank profile and `movement@0.1.0` with its locally compiled Wasm guest through the same loader.
2. Split startup into role-specific Bevy apps. Register one authoritative 3D simulation with a fixed tick, and a visible client scene with input and a camera. Add real Lightyear endpoints, a protocol and explicit replication.
3. Give the host a supervised worker exchange and commit validated results at the tick boundary. Keep movement ABI v2 unchanged. Prove a negative case for every accepted effect.
4. Run the [three-process gameplay check](runtime.md#first-playable-session) plus the isolated worker. Record observable state from both clients and the server before adding hinge operations.

## Decisions for Voice

Voice confirmed Windows and Linux first. The required Mac follow-up covers the client, editor and headless dedicated server on Apple silicon only. Both mobile clients require full PC addon parity. No dates, Intel Mac, mobile editor or mobile dedicated server commitment has been made. Test minimum versions and hardware limits on actual devices before publishing them.

DuckDB and Landmass with Rerecast are confirmed. Qualify DuckDB on every workload and the navigation plugins on the patched Bevy and Rapier stack. The viewport bridge, scene round trip, physics synchronization, speech models and worker budgets also need engineering trials. A second database or replacement navigation stack would change the agreed scope. Bring a choice back to Voice only if the results require a change to features, compatibility, cost or release scope.

## Where work belongs

Keep one private WRECKSHOP repository and use the [Git handoff](../team.md#git-handoff)
at accepted milestones. GitHub tracks the vendored engines and local patches
with the rest of the source. Public guides are built separately from internal
planning. Publishing a site requires its own release decision.

Use Xmake for workspace tasks on each supported platform. Cargo owns Rust
packages and incremental compilation. Use Xmake for additional native libraries
outside Cargo, with pinned sources and platform-specific checks. Retain the
language compiler catalog. Measure clean and incremental builds on the same
inputs before reporting any speed improvement. The portable bootstrap currently
targets Windows x64. Linux and macOS still need native qualification.

Use the existing [source map](../organization.md#engine-source-layout). Keep shared schemas, package resolution and simulation contracts in `game/shared/`, authorities in `game/server/` and player-facing features in `game/client/`. Keep the host, worker and bindings in `game/runtime/`. Mode authors build, version and test each reusable Wasm mode as a package through the public SDK. Experience profiles select its version and realm entries. Keep mode and experience logic out of the platform. The standalone editor belongs in `editor/` as a separate workspace application when implemented. Share asset, project and package code through documented interfaces. Avoid adding empty folders for future products.

Keep authored projects, fixtures, expected outcomes, dependency pins, migration samples and test definitions in source control. Generated tools, logs, scratch and validation runs under `.data/` must be disposable. Installed player saves and creator projects need independent durable storage. No acceptance criterion may depend on recovering a deleted local run directory.

[Xmake](../../xmake.lua) exposes workspace commands through the existing [PowerShell launcher](../../tools/wreckshop.ps1). Cargo owns Rust dependencies and compilation. Reuse the same compiler catalog, subject names, labels and retention for new runners. Put internal planning in `markdowns/`, reader guides in [documents](../../documents/README.md) and the public site in [website](../../website/README.md).
