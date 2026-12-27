# WRECKSHOP engine and platform plan

**27 December 2026 · Planning baseline** · [Core game](core.md) · [Source audit](audit.md) · [Multiplayer and addons](runtime.md) · [Editor and content](editor.md) · [Packages and operations](packages.md) · [Acceptance and EGP crosswalk](acceptance.md)

Build a multiplayer game platform around Bevy. The [core game](core.md) gives creators reusable tools and services. **Sandbox is an independent experience**, built like an addon through the same public SDK as any other game. A creator can start from a blank mode, publish a reusable tool or make a full experience without installing Sandbox.

**Where we are** — The current application can inspect one checked-in experience and eleven addon packages. It registers the multiplayer and physics plugins. The worker can run explicit fixture checks separately. Connecting them in a playable session is the next engineering milestone.

**Next proof** — Run one authoritative host and two separate graphical clients in [movement](../../experiences/movement/experience.toml). The existing [Rust addon](../../addons/rust/movement) must cause a shared Rapier object to move through the live Wasmtime worker. Both clients must see the same result. Grant denial, stale handles, a bad batch and a worker failure must leave the world consistent. Then build a hinged gate with an independent sensor and alarm.

## What governs this plan

1. The current WRECKSHOP decisions below take precedence. The [organization rules](../organization.md) and [agent guide](../../AGENTS.md) govern how work is done.
2. Use the [EGP review](audit.md#source-record) as a checklist of player needs, creator workflows and failure cases. Prefer the [native Bevy design](core.md#native-bevy-design). Reconsider each inherited approach against the pinned stack. Keep EGP's internal APIs, library choices, old milestone order, staff assignments, permissions and test verdicts in EGP.
3. Validate proposed implementation details against the pinned code. Before adopting a dependency, demonstrate the gap it fills, test the integration, estimate maintenance costs and verify redistribution terms. Record the choice and evidence in the owning document.
4. [Current setup](../../README.md) describes what can run today. The roadmap records intended outcomes. No milestone passes by appearing here.

## Confirmed scope

| Decision | WRECKSHOP direction |
| --- | --- |
| Engine | Keep Bevy's ECS, schedules, assets, scenes, transforms, input, game UI, animation, audio and rendering. Use Rapier 2D and 3D for physics and Lightyear with its Replicon backend for multiplayer. |
| Core game | Implement the trusted platform and general addon tools in `game/`. Keep the engine trees in `engine/`. Expose public contracts through `sdk/`. A server controls shared effects. |
| Sandbox | Build `experiences/sandbox/` as a separate, replaceable package with ordinary realm profiles, permissions and tests. Its gameplay, assets and chosen tools stay out of the core. |
| Creators | Deliver a [standalone native Rust editor](../../editor/README.md) in `editor/`. GPUI Community Edition owns the desktop UI. Bevy crates handle the viewport and gameplay input. Keep Bevy UI in the game and leave SDL3 out. |
| First content | Blender via glTF or GLB, with textures, materials, audio, colliders and scene metadata. Use native Bevy capabilities first and add focused import and validation steps. |
| Programming | Retain all [eleven languages](../../sdk/languages/README.md), one versioned guest ABI, private Wasmtime instances and typed host services. Start live play with Rust. WESL ships as a separate asset. |
| Scale | Target 128 players at a 60 Hz simulation rate and native 2560 × 1440 at 144 Hz. Treat these as **stretch targets** until measurements justify a release guarantee. Report normal play and the crowded yard separately. |

## Product goals carried forward

- Start from an empty experience. Let authors select or replace their own tools and providers. Prove cross-game reuse early with a course and puzzle room.
- Start with offline local packages. Integrate Steam Workshop next for free games, modes, addons and profile collections. Keep direct hosting, private sharing and independently runnable standalone exports. Ship a launcher, local profile manager and updater. See [distribution](packages.md#distribution).
- Keep multiplayer opt-in by component. Use the same authoritative rules for solo, listen and dedicated play. Preserve offline saves, undo, migration, reconnect and all four [listen-host policies](packages.md#hosting-and-community).
- Carry forward the full creator journey, including templates, nested prefabs, shared CLI, built-in Git, separately trusted native editor tools, isolated previews and packaging. Include accessibility, social features, moderated voice and text, and offline English speech. Track public launch and stable 1.0 separately.

These are planning defaults drawn from EGP. Specific providers, storage engines, limits and SDK names remain proposals until justified in WRECKSHOP. The [audit](audit.md#where-wreckshop-differs) records the deliberate changes. Product work does not depend on the archive.

## Products and systems

| Native target | Client | Standalone editor | Dedicated server | Validation order |
| --- | --- | --- | --- | --- |
| Windows | Bevy/wgpu Vulkan | Vulkan viewport | Headless | First, using the existing Windows x64 toolchain |
| Linux | Bevy/wgpu Vulkan | Vulkan viewport | Headless | First alongside Windows, beginning with native x86_64 setup and server parity |
| macOS | Bevy/wgpu Metal | Metal viewport | Outside launch scope | Keep compatible now and qualify on real macOS before launch |

These are release targets. Today's tooling is Windows x64 first and the windowed entry point forces Vulkan. Qualify OS versions, CPU architectures, driver minima, display configurations and installation requirements with native packages. Do not claim macOS or Linux from Windows builds. Test Windows ↔ Linux clients and servers in both directions, then a Mac client against both. A listen host can run local simulation inside a graphical product independently of dedicated server packaging.

## Delivery order

Each row has an observable exit. Plan Linux setup, the [editor viewport proof](editor.md#first-viewport) and the local package format alongside movement. The first session can run without the editor, public services, shader packs or a multi-language live port.

| Stage | Dependencies and work | Evidence to advance |
| --- | --- | --- |
| 0 · Establish the baseline | Pin the source and feature graph. Compose client, server and test apps from Bevy plugins. Generalize experience selection and start the [world and ABI checks](runtime.md#before-the-first-session). | An empty experience starts and exits with Sandbox absent. Record Windows and Linux prerequisites and results separately. Require headless lifecycle and worker checks on each system being claimed. |
| 1 · First playable | Use the existing movement experience, one worker and two real connections. Follow the [session script](runtime.md#first-playable-session). | A visible object moves only on accepted guest intent. Both clients converge, including after faults and a late join. Repeat over the Windows/Linux matrix before claiming both. |
| 2 · Build together | Add grab, rotate, freeze, weld, hinge, undo, persistence and the gate. Prove the first [Blender round trip](editor.md#first-import) and a local package install with Steam absent. | Two builders use a saved gate. A C# sensor drives a Luau alarm through public contracts. A C++ tool can be replaced. Local profile restart and recovery pass. |
| 3 · Open the platform | Start Workshop integration after local delivery works. Develop the standalone editor and CLI. Build Sandbox through the public SDK and ordinary package pipeline. | [Switch experiences](core.md#make-the-separation-testable) on the same binaries. A clean SDK builds and shares an original map and configurable addon. Reuse a sensor in three experiences and race logic in two. Record conformance for all eleven SDKs. |
| 4 · Operate worlds | Finish saves, migrations, listen-host recovery, discovery, identity, administration, communications, offline English speech, moderation, launcher, Workshop and standalone delivery. Exercise import, shader, update and rollback failures throughout. | Offline, LAN, direct and online play have independent evidence. Interrupted joins, updates and host transitions recover without duplicating acknowledged work. |
| 5 · Qualify launch | Complete the [acceptance register](acceptance.md) against matched packages. Test all three graphical targets and both dedicated targets. Record minimum hardware and the separate [scale results](acceptance.md#performance-method). | Publish a decision for every supported product, API, platform and feature. Identify unsupported limits. A labeled test build has a narrower stated scope than full public launch. |
| 6 · Designate 1.0 | Maintain compatibility fixtures from the first versioned packages. Freeze supported contracts only after migration, recovery and independent consumer evidence. | The oldest supported projects, packages and populated saves upgrade on copies. Last supported pre-1.0 guest binaries still run unchanged. Publish supported ranges and deprecations. |

## What to implement first

1. Separate the [embedded movement fixture](../../game/runtime/addon-host/mod.rs) from the general experience loader. Keep `--catalog` offline. Resolve a blank profile and `movement@0.1.0` with its locally built Rust module through the same path.
2. Split startup into role-specific Bevy apps. Register one authoritative 3D simulation with a fixed tick, and a visible client scene with input and a camera. Add real Lightyear endpoints, a protocol and explicit replication.
3. Give the host a supervised worker exchange and commit validated results at the tick boundary. Keep the current ABI unchanged. Prove a negative case for every accepted effect.
4. Run the [three-process gameplay check](runtime.md#first-playable-session) plus the isolated worker. Record observable state from both clients and the server before adding hinge operations.

## Decisions for Voice

No owner decision blocks movement, the Blender import or the GPUI viewport proof. The remaining product scope to confirm in voice mode before Mac packaging is the supported Mac hardware audience, including whether Intel Macs are required alongside Apple silicon. The operating system, renderer and editor toolkit are settled. Test minimum versions and hardware limits on actual devices before publishing them.

Treat the viewport bridge, scene round trip, physics synchronization, speech models, database implementation and worker budgets as engineering trials. Bring a choice back to Voice only if the results require a change to features, compatibility, cost or release scope.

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

Use the existing [source map](../organization.md#engine-source-layout). Keep shared schemas, package resolution and simulation contracts in `game/shared/`, authorities in `game/server/` and player-facing features in `game/client/`. Keep the host, worker and bindings in `game/runtime/`. Put experience-specific logic in packages. The standalone editor belongs in `editor/` as a separate workspace application when implemented. Share asset, project and package code through documented interfaces. Avoid adding empty folders for future products.

Keep authored projects, fixtures, expected outcomes, dependency pins, migration samples and test definitions in source control. Generated tools, logs, scratch and validation runs under `.data/` must be disposable. Installed player saves and creator projects need independent durable storage. No acceptance criterion may depend on recovering a deleted local run directory.

[Xmake](../../xmake.lua) exposes workspace commands through the existing [PowerShell launcher](../../tools/wreckshop.ps1). Cargo owns Rust dependencies and compilation. Reuse the same compiler catalog, subject names, labels and retention for new runners. Put internal planning in `markdowns/`, reader guides in [documents](../../documents/README.md) and the public site in [website](../../website/README.md).
