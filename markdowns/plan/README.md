# WRECKSHOP engine and platform plan

**27 December 2026 · Planning baseline** · [Core game](core.md) · [Source audit](audit.md) · [Multiplayer and addons](runtime.md) · [Editor and content](editor.md) · [Packages and operations](packages.md) · [Acceptance](acceptance.md)

[Fixture and validation decisions](coverage/fixtures.md) · [Library choices and trials](libraries.md) · [Rust and Bevy integration](bindings.md) · [Wasm C ABI and creator bindings](abi.md)

[Creator API](creator-api.md) · [Publishing gameplay APIs](contracts.md) · [Gameplay service boundaries](service-boundary.md) · [Executable SDK tests](sdk-tests.md) · [Diagnostics and profiling](diagnostics.md) · [Check order and owners](delivery.md) · [Decisions](decisions.md)

Build a multiplayer game platform around Bevy. Creators build games against WRECKSHOP’s public SDK. The [core game](core.md) provides reusable services. **Sandbox is an independent experience** that uses the same tools as any other game. Prove an author can build, export and play [an original game](core.md#build-an-original-game-from-the-installed-sdk) from an empty project without Sandbox, native plugins or platform edits.

**Where we are** — The current application can inspect one checked-in experience and nine addon packages. It registers the multiplayer and physics plugins. The worker can run explicit fixture checks separately. Connecting them in a playable session is the next engineering milestone.

**Next playable proof.** After the [stage 0 prerequisites](delivery.md#first-run-and-parallel-work), run [movement](../../experiences/movement/experience.toml) on Windows hardware. One 60 Hz headless host uses one supervised worker to run the [Rust v2 guest](../../addons/rust/movement). Two separate graphical clients take turns moving the same Rapier object and agree on contacts and state at confirmed ticks. Test contention, late join, reconnect, denial, a stale handle, atomic host rejection and worker recovery. Record client guest execution separately. Then build the gate, sensor and alarm.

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
| [Gameplay boundary](core.md#wasm-gameplay-boundary) | The [standard loader](runtime.md#selected-project-and-play) runs the selected project, mode, resolved addon graph, effective settings and realm profiles. All executable experience, mode and addon logic runs as Wasm guests, including Sandbox and first-party projects. Editor Play, clients and servers share one versioned public C ABI. Only data, assets and WESL are non-gameplay payloads outside Wasm. |
| [Module ownership](bindings.md#module-ownership) | Verify bindings, assign one independently removable Rust owner per feature and prove its implementation through an existing Bevy plugin or thin adapter. Expose missing reusable gameplay capabilities through the public Wasm C ABI. Keep one implementation per job. Pure tooling functions need no plugin. |
| Steam | The [optional desktop integration](../upstreams.md#steamworks-compatibility) initializes client services and handles callbacks. Workshop, verified online identity and any future transport choice require independent evidence. Preserve Steam-free local play. |
| Sandbox | Build `experiences/sandbox/` as a separate, replaceable package with ordinary realm profiles, permissions and tests. Its gameplay, assets and chosen tools stay out of the core. |
| Fair play | Provide [WRECKSHOP-owned anti-cheat](core.md#fair-play) across desktop, mobile and headless hosting. Keep detection separate from server authority, preserve legitimate mods and offline use, and require no outside detection provider. |
| Editor | Deliver a [standalone native Rust editor](../../editor/README.md) in `editor/`. Use one Bevy app for the viewport, input and desktop workspace. Build the interface with Bevy UI and Feathers. Keep the [native core](editor.md#core-and-optional-tools) usable with all extensions disabled. Ship most advanced tools as independently switchable Wasm extensions. Keep Bevy UI in the game and leave SDL3 out. |
| [Creator tools](core.md#creator-tools-and-project-play) | All creator-written development and editor extensions run as Wasm guests, including C++ compiled to Wasm. Select and activate each locally. Use editor-only operations on the common public C ABI for authoring, inspection, debugging and profiling. Keep them out of gameplay, including Play sessions. No creator DLLs, direct Bevy links or native API mirrors. |
| First content | Blender via glTF or GLB, with textures, materials, audio, colliders and scene metadata. Use native Bevy capabilities first and add focused import and validation steps. |
| Database | Use [DuckDB](packages.md#one-database-engine) as the single database for all offline, analytical and hosted roles. Separate stores and deployment modes as needed. Qualify recovery and concurrent transactions on the actual workloads. |
| Speech | Use [sherpa-onnx](packages.md#offline-speech) for offline recognition and text-to-speech. Qualify the inference runtime, model packs, rights and measured results separately. |
| Terrain and textures | Use [FastNoise2 with FastSIMD](core.md#terrain-and-procedural-textures) for terrain and procedural textures. Preserve versioned recipes and edited cells. |
| Navigation | Use [Landmass and Rerecast](runtime.md#character-navigation) through the existing Bevy plugins. Supply 2D mesh input independently of the multi-level 3D bake. Landmass handles routes and avoidance. Rapier resolves physical movement. |
| Platform data | [Glaze](core.md#platform-data) is selected for qualification, including typed records, validation, queries and performance. Preserve the existing manifest workflow until equivalent behavior and a compatible migration are proven. |
| [Creator bindings](abi.md) | Make the [first addon](creator-api.md#first-addon) usable without editing Wasm plumbing. Require [hands-on checks](sdk-tests.md#creator-usability) for each language. Support all [nine languages](../../sdk/languages/README.md). Generate idiomatic, typed calls from one definition per feature. Require discoverability, measured overhead and executable guest assertions checked independently against actual host effects in every applicable context. Start live play with the Rust movement guest compiled to Wasm. Preserve private Wasmtime instances and typed host services. |
| Scale | Require 60 Hz at the declared supported load and measured minimum client responsiveness. Report the 128-builder yard, normal play and yard clients separately. The full yard at 60 Hz and native 2560 × 1440 at 144 Hz are **stretch targets**. |

## Product goals carried forward

- Start from an empty experience. Let authors publish their own gameplay APIs and replace tools and providers through Wasm. Prove cross-game reuse early with a course and puzzle room.
- Start with offline local packages. Integrate Steam Workshop next for free games, modes, addons and profile collections. Keep direct hosting, private sharing and independently runnable standalone exports. Ship a launcher, local profile manager and updater. See [distribution](packages.md#distribution).
- Keep multiplayer opt-in by component. Use the same authoritative rules for solo, listen and dedicated play. Preserve offline saves, undo, migration, reconnect and all four [listen-host policies](packages.md#hosting-and-community).
- Deliver templates, nested prefabs, shared CLI, integrated Git tools, optional personal workflow helpers, isolated previews and packaging. Require a [clean stock editor](sdk-tests.md#wasm-authoring-tools) to reopen, edit, recook and export the shared project without those helpers. Include accessibility, social features, moderated voice and text, and offline English speech. Track public launch and stable 1.0 separately.

These are planning defaults drawn from EGP. Unselected providers, limits and SDK names remain proposals. The confirmed integrations above still require qualification. The [audit](audit.md#where-wreckshop-differs) records the deliberate changes. Product work does not depend on the archive.

## Products and systems

**Current scope · [D-25](decisions.md).** Develop and test on Windows x64 only. Run the client, worker, headless server and multiplayer checks there, then the editor when its target exists. Defer Linux setup, CPU, headless, graphics and cross-platform runs to platform qualification. No Linux result is required to close Stage 1 or start Stage 2.

**Portability.** Keep gameplay rules, SDK contracts, project formats and editor commands independent of the OS. Use Bevy and Rust's portable APIs first. Isolate unavoidable platform calls in the owning module and keep target-specific tools in their respective build definitions. Review [platform boundaries](audit.md#platform-boundaries) with each change. Windows results establish Windows behavior only.

| Native target | Client | Standalone editor | Dedicated server | Validation order |
| --- | --- | --- | --- | --- |
| Windows | Bevy/wgpu Vulkan | Vulkan viewport | Headless | First, using the existing Windows x64 toolchain |
| Linux | Bevy/wgpu Vulkan | Vulkan viewport | Headless | Deferred. Qualify CPU, worker, headless server, graphics and cross-play before initial launch. |
| macOS on Apple silicon | Bevy/wgpu Metal | Metal viewport | Headless | Required after initial launch. Qualify arm64 packages on Mac hardware. |
| Android | Required after launch with full addon parity | Uncommitted | Uncommitted | Separate native build, runtime and store decisions. No launch date set. |
| iOS | Required after launch with full addon parity | Uncommitted | Uncommitted | Separate native build, runtime and store decisions. No launch date set. |

**Initial launch covers Windows and Linux.** Apple silicon macOS, Android and iOS are required follow-ups with no dates set. They do not gate the first release. Today's tooling is Windows x64 first and the windowed entry point forces Vulkan. Qualify OS versions, CPU architectures, driver minima, display configurations and installation requirements with native packages. Test the four Windows and Linux client/server pairs for initial launch. At the Mac release, complete all nine desktop client and server OS combinations, including Windows and Linux clients joining a Mac server. A listen host can run local simulation inside a graphical product independently of dedicated server packaging.

[Android and iOS](acceptance.md#mobile-client-parity) must run the same packages and client behavior across all nine languages. A missing operation or protection blocks that platform. Evaluate build feasibility, native execution and distribution separately. Mobile clients add six client-to-desktop-server combinations to the compatibility matrix.

## Delivery order

Use [Check order and owners](delivery.md) for prerequisites and handoffs. Plan the [editor viewport](editor.md#first-viewport) and Windows packages alongside movement. Retain the [Linux setup](audit.md#linux-setup) for launch qualification. Stage 1 needs no editor, public service, shader pack or second live guest language. Begin import, shader, update and recovery trials as their inputs become available.

**Between Stages 1 and 2.** MAIN records [Stage 1 completion](acceptance.md#stage-1-completion)
before the [SDK foundation](sdk-tests.md#sdk-foundation) begins. Use the
accepted movement contract to teach editing, running and fixing an addon
in each language. Require nine independent passes before Stage 2 features.
This checkpoint leaves the seven stages and later live SDK checks intact.

| Stage | Dependencies and work | Evidence to advance |
| --- | --- | --- |
| 0 · Establish the baseline | N0 inventories available inputs and artifacts. Record gaps. Migrate layout and discovery in [N0-REG](audit.md#build-readiness) before new workspace members, loader changes or fixtures. Record R0. | Pass the isolated in-memory 0A hierarchy check, the Rust scalar subset of 0B-REF and CORE-00, a separate windowless guest-free startup and exit with Sandbox absent. Keep the offline catalog working. Record Windows and Linux readiness separately. |
| 1 · First playable | Run the [Windows movement session](runtime.md#first-playable-session) with one headless host, one worker and two graphical clients under LIVE-01. Add the platform menu, camera and movement selection here. | Confirm both clients see only accepted effects, including after faults, late join and reconnect. Record partial N2, R4 and PLAY-02. Close on Windows evidence. |
| 2 · Build together | Start the [native Bevy workspace trial](editor.md#viewport-trial) alongside the independent SDK checks. Test the C++ tool, C# sensor and Luau alarm independently through Wasm. Use minimal Sandbox and blank-mode fixtures built with the ordinary SDK for partial construction checks. Try the first [Blender round trip](editor.md#first-import) and a local install without Steam. | Close the EDIT-01 viewport trial. Two builders grab, rotate, freeze, weld, hinge, undo and reopen a saved gate. Replace the tool and drive the alarm from the sensor. Check local profile restart and recovery. Record early offline speech and host transfer trials. |
| 3 · Open the platform | Complete functional N1, 0B-REF, N2 and R1–R4. Pass worker containment under ISO-01 before admitting third-party content. Close local PLAY-01 after PROFILE-01 and its other prerequisites. Begin Workshop with a collection for PROFILE-02. After PLAY-01, R4 and STORE-01, complete PLAY-02 then PLAY-03 on [matched development builds](delivery.md#development-candidates). | Trace live guests in nine languages with the staged SDK. Verify R4 at supported load. [Switch experiences](core.md#make-the-separation-testable), reopen the gate, return to blank, reuse a sensor in three experiences and race logic in two. Build and share a map and configurable addon. Installed SDK qualification follows in stage 5. |
| 4 · Operate worlds | Retest construction checkpoints at supported load and close STORE-02 before STORE-03. Run COMPAT-01 fixtures before PLAY-04. Finish functional OPS-03 after PROFILE-02. Complete PLAY-05 after PLAY-04, OPS-01 through OPS-03, PROFILE-03 and STORE-03. | Verify saves, migrations, discovery, identity, administration, communications, offline English speech, moderation, launcher and standalone delivery. Test offline, LAN, direct and online play separately. Recover interrupted joins, updates and host transfers on both launcher and independent standalone paths without duplicating acknowledged work. |
| 5 · Qualify launch | Test matched Windows and Linux client, editor and dedicated server candidates. Qualify the installed SDK, original game and authoring helpers. Cover six shader families. Close S6 before final client performance verdicts. For REL-01 after S3–S5, repeat packaged OPS-03 then PLAY-05, including rollback. | Pass every applicable mandatory [launch check](acceptance.md) on final artifacts. Include CORE-01 and FAIR-01. Record measured limits with the decision. Record [server, normal client and yard client results](acceptance.md#performance-method) separately, including missed, invalid or unavailable 128-builder and 144 Hz stretch results. |
| 6 · Designate 1.0 | After launch, qualify the oldest supported projects, assets, profiles and populated saves on copies. Run unchanged prior guests, including the last supported pre-1.0 binaries. | V1-01 requires migration, recovery and independent consumers. Publish supported ranges and deprecations. Repeat affected compatibility checks on every later same-major candidate. |

## What to implement first

1. Freeze the available baseline and expected checks. [Migrate layout tests](audit.md#build-readiness) before changing the workspace or the [embedded movement fixture](../../game/runtime/addon-host/mod.rs). Map current consumers and fixture ownership under R0.
2. Finish the [stage 0 preparation](delivery.md#first-run-and-parallel-work), including the `wreck_` prefix change and the switch to the LLVM Windows target. Then run [0A and the Rust movement worker check](runtime.md#before-the-first-session) independently. Split startup by Bevy app role. Generalize experience selection, preserving offline `--catalog`. Start and exit a guest-free experience under CORE-00. In stage 1 resolve `movement@0.1.0` and its local Rust guest with the same loader.
3. Connect one authoritative 3D simulation and two visible clients with input, cameras, real Lightyear endpoints, a protocol and explicit replication. Supervise the worker and commit validated results at the fixed tick boundary. Keep the movement v2 record layout and behavior.
4. Run the [three-process gameplay check](runtime.md#first-playable-session) plus the isolated worker. Compare server and client observations with positive and negative controls before adding hinge operations.

## Decisions for Voice

Voice confirmed Windows and Linux first. The required Mac follow-up covers the client, editor and headless dedicated server on Apple silicon only. Both mobile clients require full PC addon parity. No dates, Intel Mac, mobile editor or mobile dedicated server commitment has been made. Test minimum versions and hardware limits on actual devices before publishing them.

DuckDB and Landmass with Rerecast are confirmed. Qualify DuckDB on every workload and the navigation plugins on the patched Bevy and Rapier stack. The native editor viewport, scene round trip, physics synchronization, speech models and worker budgets also need engineering trials. A second database or replacement navigation stack would change the agreed scope. Bring a choice back to Voice only if the results require a change to features, compatibility, cost or release scope.

The [decisions](decisions.md) record every answer and the section that applies it. None is open.

## Where work belongs

Keep one public WRECKSHOP repository and use the [Git handoff](../team.md#git-handoff)
at accepted milestones. GitHub tracks the vendored engines and local patches
with the rest of the source. Public guides are built separately from internal
planning. Publishing a site requires its own release decision.

Use Xmake for workspace tasks on each supported platform. Cargo owns Rust
packages and incremental compilation. Use Xmake for additional native libraries
outside Cargo, with pinned sources and platform-specific checks. Retain the
language compiler catalog. Measure clean and incremental builds on the same
inputs before reporting any speed improvement. The portable bootstrap currently
targets Windows x64. Linux and macOS still need native qualification.

Use the existing [source map](../organization.md#engine-source-layout). Keep shared schemas, package resolution and simulation contracts in `game/shared/`, authorities in `game/server/` and player-facing features in `game/client/`. Keep the host, worker and bindings in `game/runtime/`. Mode authors build, version and test each reusable Wasm mode as a package through the public SDK. Experience profiles select its version and realm entries. Keep mode and experience logic out of the platform. The standalone editor belongs in `editor/` as a separate workspace application when implemented. Share asset, project and package code through documented interfaces. Put game modes in `experiences/`, content-only packages in `content/` and editor tools in `editor-tools/`. Create a folder with its first real package.

Keep authored projects, fixtures, expected outcomes, dependency pins, migration samples and test definitions in source control. Generated tools, logs, scratch and validation runs under `.data/` must be disposable. Installed player saves and creator projects need independent durable storage. No acceptance criterion may depend on recovering a deleted local run directory.

[Xmake](../../xmake.lua) exposes workspace commands through the existing [PowerShell launcher](../../tools/wreckshop.ps1). Cargo owns Rust dependencies and compilation. Reuse the same compiler catalog, subject names, labels and retention for new runners. Put internal planning in `markdowns/`, reader guides in [documents](../../documents/README.md) and the public site in [website](../../website/README.md).
