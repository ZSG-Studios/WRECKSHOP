# The core game and its experiences

[Plan](README.md) · [Current source](audit.md#capability-findings) · [Runtime](runtime.md) · [Packages](packages.md) · [Source layout](../organization.md#engine-source-layout)

**The core game provides tools. Experiences decide how to use them.**
WRECKSHOP should run a racing game, a puzzle room or an empty project on a machine that has never installed Sandbox. Installing Sandbox adds one experience. Removing it leaves the core and other experiences usable.

## Where a feature belongs

| Owner | Builds | Example for a hinged door |
| --- | --- | --- |
| Bevy and the engine plugins | ECS, schedules, input, assets, UI, rendering, physics and networking | Entities, transforms, Rapier bodies and joint, Lightyear replication |
| Core game in `game/` | Reusable tools and services for every creator | Pick a surface, move a preview, validate anchors, connect bodies, observe joint angle, replicate and undo the change |
| Creator SDK in `sdk/` | Public, versioned data and operations implemented by the core | Documented units, handle types, query, joint request, result and change notification |
| Tool addon in `addons/<language>/<type>/` | A reusable interaction, packaged behavior or interface | Let the player pick two anchors, set a hinge limit and confirm placement |
| Sandbox in `experiences/sandbox/` | Its own realm profiles, policy, maps, default tool selection, HUD, sounds, assets and tests | Start in a workshop, offer the tool, choose starting parts and decide who may build |

The same joint operation can steer a vehicle or rotate a puzzle bridge. A creator can write a different tool or use the operation without a tool UI. If the SDK lacks a general operation, implement it in the appropriate core feature, document it and test it outside Sandbox. Keep a package's gameplay choices in the package.

## Wasm gameplay boundary

**Confirmed in Voice.** WRECKSHOP's Rust platform loader owns every native
gameplay integration. Every experience, game mode and addon runs its executable
gameplay in Wasm through the same [versioned C ABI](abi.md). This includes
Sandbox, first-party examples and guests authored in Rust. The rule holds in
editor play, offline play, listen sessions, clients and dedicated servers.

| Layer | Owns | Boundary |
| --- | --- | --- |
| Experience and addons | Rules, player interactions, HUD choices and reusable tools | Compose packages by manifest. Execute behavior in the selected realm's Wasm guest. Use the public SDK even when the author also develops WRECKSHOP. |
| SDK and worker | Idiomatic language bindings, the guest exchange and results | Translate versioned records and opaque IDs. Never expose a Bevy world, native pointer, engine plugin, library handle or private function to a package. |
| Rust loader and host | Selection, realm lifecycle, dispatch and authoritative effects | Route platform operations to their Rust owners and [creator APIs](contracts.md) to the selected Wasm providers. The [tick contract](runtime.md#one-authoritative-tick) determines when results take effect. |
| Bevy and libraries | ECS resources, systems, scheduling and specialized services | Register the appropriate [feature modules](bindings.md#module-ownership) once per app role. Keep native bindings private to those modules. |

Manifests, scenes, assets and [WESL](editor.md#shader-assets) remain data or
rendering inputs. A content-only package needs no empty Wasm stub.

### Creator tools and project play

**Confirmed in Voice.** Creators develop for WRECKSHOP through its
[public SDK](creator-api.md). The built-in [editor](editor.md) is a native
Rust application built directly on Bevy. One application owns the desktop
window, Bevy UI with Feathers widgets, input routing and scene viewport.
The editor owns authored documents independently of the live world.
Play invokes the native game loader with the
chosen project, resolved addon graph, settings and realm profiles. The
loader runs the actual game guests through the same path used by a packaged
release.

All creator-written development and editor extensions run as Wasm guests,
including C++ compiled to Wasm. The editor offers a distinct authoring
operation set through the common [versioned Wasm C ABI](abi.md). It covers
commands, panels, inspectors, gizmos, import workflows, document edits and
typed [inspection, debugging and profiling](diagnostics.md). Tools see
WRECKSHOP project records, authored IDs and typed observations from the
selected play session. Direct Bevy links, creator DLLs, engine objects and
arbitrary mirrors of native APIs are outside the SDK.

Select and activate each tool explicitly on the local installation. Keep
its authoring lifecycle separate from the game's play session. Stopping
play ends its diagnostic subscription. Disabling the tool ends its
authoring callbacks. Player and dedicated server contexts expose only
their own operation sets. The authored project can play on a stock
installation with the tool absent.

**When Sandbox needs a new operation**, first look for one it can compose
from the SDK. If a joint needs a missing angle query, implement that query
once in the Rust physics feature and exercise it from Bevy. Define the
public result, units, availability and errors. Generate the bindings and
test the same contract from Sandbox and a separate puzzle room. Keep the
door rule in the guest. A private Sandbox hook, a hard-coded mode branch
or an extra native SDK fails [core independence](acceptance.md#core-game-independence).

## Native Bevy design

Platform-owned [Bevy plugins](../../engine/bevy/crates/bevy_app/src/plugin.rs) register their own data, systems and tests at app startup. The game loader uses those features to load a creator's experience as data, assets and Wasm. Creator extensions use the editor's public operations. Selecting an experience should never require compiling a custom game executable.

| Need | Bevy implementation to start with | What WRECKSHOP adds |
| --- | --- | --- |
| App roles | [Plugin groups](../../engine/bevy/crates/bevy_internal/src/default_plugins.rs) and explicit Cargo features | Shared contracts in both apps, role-specific endpoints, rendering only in graphical apps. Follow the [role split](runtime.md#before-the-first-session) for Cargo features and the server dependency check. Build a headless test with just the plugins used by the feature. |
| Live state | ECS components on entities, queries, resources and [relationships](../../engine/bevy/crates/bevy_ecs/src/relationship) | Stable external IDs, ownership and revision checks. Keep one authoritative copy of each simulated value. Use a Rapier constraint for a physical joint. A scene parent expresses a transform relationship. |
| Experience lifetime | [States](../../engine/bevy/crates/bevy_state/src/lib.rs), entry and exit systems, [scoped entities](../../engine/bevy/crates/bevy_state/src/state_scoped.rs) | Resolve, load, run, leave and recover a session. Release session assets, guest stores, jobs, subscriptions and input capture on exit. Keep platform menus usable after a failed load. |
| Actions and feedback | [Messages](../../engine/bevy/crates/bevy_ecs/src/message/mod.rs) for buffered work, [events and observers](../../engine/bevy/crates/bevy_ecs/src/event/mod.rs) for focused reactions | Correlate intents to confirmed ticks and route results to eligible consumers. Keep durable receipts separately. Do not rely on observer order for authority. |
| Timing | [Fixed schedules](../../engine/bevy/crates/bevy_app/src/main_schedule.rs), ordered system sets, Rapier's fixed hook and Lightyear ticks | Order the few boundaries that require it. Let Bevy parallelize independent systems. Keep input sampling and presentation independent of the number of fixed steps per frame. |
| Content | `AssetServer`, typed asset handles, glTF, Bevy scenes and [custom loaders](../../engine/bevy/examples/asset/custom_asset.rs) for missing formats | Resolve package-local asset identities, map creator metadata and validate references. Cook shared gameplay data once. Load the appropriate visual assets per client. |
| Multiplayer | Lightyear endpoints, protocol registration and the bundled Replicon backend | Select replicating components, audience, authority and correction rules. Start with server physics and interpolated views. Add prediction only where measurements justify it. |
| Extension | Native systems apply checked gameplay operations to the world | Give Wasm a bounded view and typed intents. Keep fixed ABI layouts at the guest boundary. Internal components, queries and systems remain ordinary Rust and Bevy code. |

Use ordinary systems for internal behavior. Add an SDK operation when a creator needs it. Keep Bevy responsible for scheduling, body poses in the existing physics integration, rendering in the existing render path and synchronization in Lightyear. Avoid a parallel world model, a general event bus or a second plugin framework.

**Threads and shared work.** For each feature record the data it reads and
writes, its thread affinity, deadline and the point where results become
visible. Reject cycles in that order. Split independent queries and batch
preparation over stable input and keep cheap serial work local. Synchronize
only where an authoritative commit needs it. Prepare poses, draw batches and
audio independently. Only the owning thread touches the window, GPU device,
submission queue or audio playback. Never run blocking I/O on those threads or
in a simulation system. Send it to a bounded background task and admit its
result at the [collect phase](runtime.md#one-authoritative-tick). Give Bevy task
pools and worker processes one measured CPU budget, so adding workers cannot
starve simulation or rendering.

**Storage and change tracking.** Choose table or sparse-set storage from
profiles of the actual queries. Keep separate change cursors for saves and
replication, since each consumer reads at its own rate. Save, replicate and
correct only declared schema state and inputs. Rebuild guest views from them.

**Startup and shutdown.** Start supervision, schemas, policy, storage and
transport before assets, guests and the world, using only the services a role
includes. Shut down in reverse. Stop new work, drain or cancel pending work,
checkpoint durable state, then release each service once. Fail each startup
step in turn on a clean and an upgraded installation. Every service already
started must stop once, with the failed step named and no worker left running.
R1 covers service lifecycle and N1 the native products.

## Platform data

Use [Glaze](libraries.md#glaze-and-world-data) for WRECKSHOP's typed documents and queries. Keep the owning Rust schemas, stable field identities and errors in [shared schemas](../../game/shared/schemas/mod.rs). Give the CLI, editor, server and player consistent results where they consume the same format. Keep the C++ implementation behind a private, versioned native adapter. Use the [integration rules](libraries.md#native-integration) for build inputs, ownership, ABI checks and target packaging.

| Responsibility | Boundary |
| --- | --- |
| WRECKSHOP documents | Qualify Glaze for typed records, validation, queries, field selection, diagnostics, readable JSON, round trips and the BEVE binary case. Compare actual workflows, allocation, throughput, latency and memory. Keep record identity independent of member ordering. |
| Current authoring files | The checked-in TOML files still use Serde and TOML. Preserve file compatibility, user edits and reliable diagnostics. Migrate individual consumers only after equivalent fixtures and a tested upgrade and recovery path. A Glaze trial does not require renaming or rewriting those files. |
| Bevy state | Bevy owns entities, reflection, components, scene composition and world serialization. Convert only deliberately exposed records. Keep native references and generic object deserialization outside the public SDK. |
| Durable storage | The [persistence service](packages.md#saves-and-services) owns transactions, conflict checks, acknowledgments, migrations and recovery. Use [DuckDB across all database roles](packages.md#one-database-engine). Document conversion remains separate. |

For R2 run a normal package, nested prefab and malformed records through the selected integration. Exercise exact debugger sequence numbers, string IDs beyond precise floating-point range, finite values, escaped Unicode, duplicate fields, large or deep inputs, deterministic ordering, missing or unknown fields and useful error offsets. Test JSON Pointer, JMESPath, JSON Patch, Merge Patch, SQLite JSONB interchange and BEVE byte, signed integer and floating-point arrays against the [format register](libraries.md#glaze-and-world-data). A compatibility format introduces no second database. Document any unsupported operation before migrating its consumer. Compare clean and warm operation on identical inputs with the current path wherever equivalent. Do not claim a speedup until the same observed result is measured.

## Terrain and procedural textures

Use [FastNoise2 with FastSIMD](libraries.md#terrain-and-procedural-textures) as the shared generator for terrain and procedural textures. Keep the generator behind one trusted service with typed, bounded grid requests. Bevy owns scheduling, image assets, scene integration and changed-region updates. Experiences choose their recipes, placement and visual style through public contracts. Do not copy an EGP extension or require Sandbox at startup.

Pin both sources, patches and target build options. Store generator and recipe version, serialized graph identity, seed, coordinates, resolution and sampling settings with the world or asset. Preserve hand edits, exclusions and stable references when rebuilding cells. Reuse only matching derived data. A missing generator or incompatible seed version needs a diagnostic and deliberate migration rather than a silent change to existing terrain.

Compare scalar reference samples and full grids on adjacent tiles and on both sides of the origin. Test procedural 2D textures and 3D fields, repeated generation, dispatch on supported CPU paths, warm and cold time, memory and boundary continuity. Define precision and determinism requirements before comparison. Verify editor preview, cook and runtime agree for each supported target. Qualify large-world scale independently of the generator choice.

Use a generated 3D texture with distinct values along each axis. Check
dimensions, slice order, seams, graph identity and sampled values after
preview, cook, reload and packaged playback. Compare [arithmetic profiles](bindings.md#fastnoise2-and-fastsimd)
separately for authoritative terrain and visual textures.

## Make the separation testable

Steps 1 and 2 close under CORE-00 at stage 0, step 3 under LIVE-01 at stage 1
and steps 4 and 5 under CORE-01 at stage 4. See their [pass conditions](acceptance.md#wreckshop-checks) and the [check order](delivery.md#qualification-order)
for leads and prerequisites. Earlier trials of a step leave its check open.

1. **Generalize selection.** The [catalog](../../game/runtime/addon-host/mod.rs) resolves experience packages and both realm profiles. [Local selection](../../game/runtime/selection.rs) currently recognizes Blank and the Rust movement fixture. Stage 1 hosting is limited to Movement. For general hosting, move fixture-specific restrictions into the fixture tests while retaining profile validation and offline catalog inspection.
2. **Start empty.** Load the [blank experience](#the-blank-experience) without a window. Enter its session, leave it and exit cleanly. A missing required provider must identify the dependency. Never silently load Sandbox as a fallback.
3. **Run movement.** Add the platform menu and a test camera. Return to the menu from the blank experience. Then use the same platform binaries to load [movement](../../experiences/movement/experience.toml) with the Rust module and perform the [two-client proof](runtime.md#first-playable-session). The lane, sensor placement and movement defaults come from this fixture. No special-case game mode belongs in the platform loop.
4. **Install Sandbox independently.** Resolve its declared packages, build the gate and replace its tool using a normal profile. Load a vehicle course using the same general joint operation and a different tool. Test refusal of the same unauthorized operation in both.
5. **Switch and remove.** Leave the world and start the blank experience again. Check for leaked entities, constraints, handlers, camera state, UI, guest work or inputs. Repeat on a clean installation without the Sandbox package. Preserve saves and other packages. Record core, addon and experience results separately.

**Starter experiences.** In a blank mode use the free camera and replace
movement, spawn, tool, HUD and round providers. An inactive provider
contributes no input, UI, timers or callbacks. Install the Sandbox blueprint
browser in a game lacking build history. Identify the missing contract
without calling private Sandbox code. In the shared race mode, test grid
spawn, controls, checkpoints, lap timing, standings and finish. Restart into
building and verify race handlers are gone. Keep the starter templates for
a blank mode, Sandbox, a guest tool, a library, a service and code-free
content distinct from the editor-only Wasm tool template. Place each in its
[package folder](../design.md#package-layout).

### The blank experience

The [Blank package](../../experiences/blank) contains declarations and a
startup suite. It needs no guest, map or asset. [CORE-00](results/CORE-00.md)
records the tested lifecycle and negative controls.

| File in `experiences/blank/` | Contents |
| --- | --- |
| `experience.toml` | `id = "blank"`, `version = "0.1.0"`, `game_mode = "none"`, `addons = []` |
| `shared/profile.toml` | `game_mode = "none"` |
| `client/profile.toml` and `server/profile.toml` | The matching `realm` and `addons = []` |
| `tests/validation.toml` | `suite = "startup"`, recorded under the subject `experiences/blank/startup` |

Reserve `none` for an experience that selects no mode. No package may claim
it. A missing, empty or unknown mode is an error and never becomes `none`.
An empty addon list is valid for any experience whose requirements are met.

**Pass.** The requested ID, resolved mode and both realm profiles match the
package. The session is entered and left once, the process exits with code
zero and no session entity or job remains. Count zero guest instances and
package callbacks, with no Sandbox files present. Offline `--catalog` still
lists every movement package.

**Fail as expected.** In temporary copies, request an unknown experience, name
an unknown mode and select an absent addon. Each run must name the bad input,
exit nonzero and start no session. A deliberate fallback to movement must fail
the comparison of requested and loaded IDs.

### Build an original game from the installed SDK

Start with a blank project and the installed public SDK and tools on a clean
machine. Author a signal puzzle where players align receivers to decode a
message. An optional countdown adds a timed variant. Define the starting
scene, controls, camera, rules, success, failure and replay in the project.
Use stock platform binaries, ordinary realm profiles and standard export.
The proof uses original content and depends only on the public SDK and
the packages authored for the exercise. A host edit, sample dependency or
experience-specific loader path fails the proof.

1. **Compose the game.** Bind named actions for selecting and tuning a
   receiver. Use public camera and picking operations for a room view and a
   close inspection view. Combine scene, query, timer and audio primitives
   with independently versioned addon tools. The server guest owns
   validation, progress and the round result. The client guest drives cue
   playback and builds an accessible HUD in Wasm. Render the same HUD with
   an optional data-only layout and the same guest handlers. Compare focus,
   narration, rebinding, events and the confirmed result. Package selection
   and replacement use the same public contracts as direct use of primitives.
2. **Play and share it.** Export through the installed editor and CLI and
   cold boot the ordinary package offline without Sandbox installed. Verify
   a complete round, retry and return to the menu. Use the same guest release
   in editor play, standalone and a dedicated session with two clients.
   Compare release identities, observable results and cleanup. Export the
   optional round countdown as a separate addon. Run it unchanged
   in an unrelated memory game through its declared contract. Remove it from
   the puzzle profile at restart. The puzzle remains playable and no
   countdown UI, audio, input, callbacks or timers survive. An experience
   that declares the timer required identifies the missing dependency
   before activation.
3. **Keep the controls independent.** For PLAY-03, install the same race
   mode and checkpoint package in Sandbox and the vehicle course. Compare
   checkpoint order, splits and finish with matching inputs. Restart each
   independently and verify that checkpoint progress and callbacks belong
   to its own session. Distinguish an experience that permits addons but
   exports no game contracts from one that closes addon loading. The first
   reports a missing contract to a dependent addon. The second refuses the
   external addon before activation and leaves the selected game playable.

Implement new game and addon contracts in Wasm using existing SDK operations.
Only when an engine primitive is missing, record its failing creator step
and a second use case in the [creator API plan](creator-api.md). Give that primitive one
[Rust feature owner](bindings.md#module-ownership), prove it through Bevy
and expose it through the versioned public ABI. Qualify generated bindings
with executable guests in the applicable languages and reproduce the
operation from unrelated games. Record the supported language and realm
matrix and observable pass conditions in the [SDK test plan](sdk-tests.md).
Keep the original game fixture blocked until it can complete through the
installed SDK.

These are planned checks. The existing checkout contains movement fixtures. It has no packaged Sandbox or live experience switcher yet.

Reproduce every official mode with the public SDK.

## Client parity across devices

Share gameplay contracts, guest artifacts, ownership, permission semantics and refusal behavior across desktop, Android and iOS. Translate touch, keyboard and controller input to the same actions in Bevy. Adapt presentation, device lifecycle and platform packaging behind the core services. Use the same creator package without a mobile fork. A required client operation must still execute on the client. Moving it to the server, stubbing a result or adding a second reduced SDK fails [mobile parity](acceptance.md#mobile-client-parity).

Test each platform against the complete guest boundary. If a native runtime, isolated execution model or required rendering capability falls short, keep that target blocked until an equivalent implementation qualifies. Keep the other targets independent.

## Fair play

WRECKSHOP owns its cross-platform anti-cheat. The product must operate independently of EAC, VAC, Steam and external detection services. Apply the same fair-play rules to desktop and mobile clients and to dedicated and listen sessions. Preserve offline play, private hosting, authorized mods, accessibility features and supported creator workflows. Account providers, Workshop availability and a particular experience are separate choices.

The server decides which actions can change a shared world. Detection concerns possible misconduct. An invalid action, network correction, broken addon or worker failure alone cannot establish misconduct. Separate technical refusals, moderation decisions and reviewable player sanctions. Daybreak owns sensitive design, privacy and verification. No complete prevention guarantee or third-party coverage is assumed. FAIR-01 records the verdicts, and public claims name only what it has shown. See [acceptance](acceptance.md#fair-play).

### What anti-cheat covers

[D-06](decisions.md) requires strong built-in coverage at launch with no kernel
component. Prevent what the server can prevent, then detect the rest.

| Kind of cheating | First defense |
| --- | --- |
| Impossible movement, speed, reach, fire rate, items or rights | The server refuses the action at commit. |
| Seeing hidden players or objects | Never send a client what it may not know, then review play that suggests hidden knowledge. |
| Aim assistance and automated input | Compare server-observed input and aim patterns over time, with accessibility inputs as permitted controls. |
| Changed game files or unapproved client code | Check release identity and integrity, and treat the result as one signal. |
| Memory reading or editing and injected code | Keep valuable state on the server and use user-mode client checks where the platform permits. |
| Forged, replayed or delayed traffic | Authenticate traffic, bound it and refuse replays. |
| Item duplication and economy abuse | Commit transfers with receipts and flag impossible histories. |
| Repeat offenders and coordinated abuse | Combine reports, history and moderation review. |

Every row needs a defense, tests and a stated limit before launch. No row
promises to catch every cheat.

- **Adaptable.** Version detection rules apart from the game and ship them
  through the verified update path. Record the rule version with each finding,
  try a new rule without sanctions first and support a quick rollback.
- **For creators.** Addons and experiences declare valid ranges and rates, mark
  protected actions, report suspicious events and subscribe to permitted
  findings for their own session. They can refuse or remove a player from that
  session. Only the platform's review process issues platform-wide sanctions.
  A creator never receives raw client scans, device data or another
  experience's findings.
- **Readable source.** No protection may rely on hidden code alone. Tuned
  thresholds, evidence and server secrets stay private on the server. The repository
  is public ([D-20](decisions.md)), with the game and editor source available and
  the rest open source. Scan each push for keys and secrets. Keep private
  anti-cheat tuning in a separate private store from the start.
- **Fair to players.** Disclose what the client checks, collect the least data
  needed, and keep review and appeal for sanctions. One signal alone never
  bans a player.

Daybreak designs and reviews this. Server leads the build, Client supplies the
client checks and Shared the creator operations.

No package can install a native detector.
