# WRECKSHOP acceptance register

[Plan](README.md) · [Evidence baseline](audit.md) · [Runtime](runtime.md) · [Editor](editor.md) · [Operations](packages.md)

This register maps the **57 checks** in EGP's acceptance matrix to WRECKSHOP.
Use the [check order and owners](delivery.md) to find prerequisites and the
[delivery stages](README.md#delivery-order) to time the work. A range covers
the first trial through functional qualification. A successful trial qualifies
only the path exercised. Repeat every applicable mandatory case on the final
artifacts. The [fixture index](coverage/fixtures.md)
supplies additional required cases. Six [WRECKSHOP checks](#wreckshop-checks)
are kept apart from the 57 EGP IDs. Use the [results](results/) for
reviewed outcomes at their recorded revisions. A plan entry confers no pass.

## Core game independence

The [experience switching test](core.md#make-the-separation-testable) is specific to WRECKSHOP. In stage 0, start an empty project without installed Sandbox files. In stage 1, load movement on the same platform. In stages 2–3, install Sandbox through the public package path, replace a tool, use its underlying operation from a second experience and return to an empty project. Compare the platform executable identities, loaded dependencies, entity counts, input bindings, worker instances and outstanding jobs. Require no Sandbox-only API, residual state or implicit fallback. CORE-00 covers the first step and CORE-01 the whole test.

## Wasm gameplay boundary

Verify the [gameplay boundary](core.md#wasm-gameplay-boundary) and [module ownership](bindings.md#module-ownership) from the same source revision. Match shared contracts, package identities and equivalent outcomes across editor play, packaged clients and dedicated servers. Record each role’s own feature graph, executable, realm, ABI version, dependencies, service registrations and effects. A headless server must not inherit the editor or rendering stack. Retain movement v2 bytes and behavior as the regression control.

| Check | Expected result |
| --- | --- |
| Sandbox and creator parity | Install Sandbox and an independently authored experience through the same package path. Run an unchanged shared gameplay guest in both and compare equivalent public ABI calls, results and committed effects. All executable experience, mode and addon logic runs as Wasm guests, including first-party logic. The native Rust platform loader alone connects gameplay to Bevy and its libraries. Verify that the package format disallows native gameplay modules and that data, assets and WESL use their respective payload paths. |
| Remove and re-add a service | Build a configuration with one reusable Rust service omitted, then rebuild with it restored. Verify its absence and return in the dependency graph and at runtime. The restored service has one Rust owner and one implementation. Trace bindings to that owner, prove the behavior through the existing Bevy plugin or a thin adapter, then exercise the public Wasm C ABI. Pure authoring functions can be tested without a Bevy plugin. |
| Required and optional features | With the service omitted, a package that requires it reports the missing feature and leaves the active composition intact. A package that declares it optional starts, reports that the feature is unavailable and still runs independent operations. Restore the service and repeat both cases through the normal package path. |
| Duplicate dependencies | Resolve two consumers that share the same compatible service dependency. Verify one dependency identity, one service registration and one effect per accepted request. Conflicting required versions report a resolution failure before activation. |
| Guest-free control | Start and exit a blank experience with no Sandbox or guest modules installed. Exercise the session lifecycle under CORE-00, and the platform menu and camera from LIVE-01 onward. Verify zero guest instances, zero package gameplay callbacks and no implicit substitution of a built-in mode. |

Apply the [binding checks](abi.md#binding-acceptance) to each public feature.
Require a working creator example, cross-language results and measured costs
alongside the existing movement, creator and packaged SDK checks. Use the
[creator API map](creator-api.md) to enumerate the public operations and
the [SDK addon test plan](sdk-tests.md) to qualify them.

Build and run real self-testing Wasm addons through the normal loader and
worker. Compare each addon’s internal assertions with an independent external
runner that checks observed outputs, effects and final state. Cover every
public operation in each advertised language and applicable realm.
Run matched passing and deliberately broken functional controls. A broken
control must fail in the expected way, and missing, skipped or mismatched
cases cannot qualify the affected operation.

## WRECKSHOP checks

These are not EGP IDs. [Check order](delivery.md#qualification-order) gives
their leads and prerequisites. All are planned.

| Check | Stage | Pass | Fail |
| --- | --- | --- | --- |
| CORE-00 | 0 | A windowless start of `experiences/blank/`, with `game_mode = "none"` and no addons, runs its session lifecycle and exits cleanly with zero guests. Sandbox files are absent and `--catalog` still works. Record it under `experiences/blank/startup`. | A guest or package callback runs, another experience or profile is substituted, the exit leaves a process or job, or `--catalog` changes. |
| LIVE-01 | 1 | Every observation in the [first playable decision](#first-playable-decision) holds on Windows. | A client disagrees with the authority at a matching confirmed tick, a refused or interrupted request has an effect, or rejoin duplicates a cue. |
| EDIT-01 | 2 | The standalone editor renders a native Bevy viewport alongside docked Feathers controls on Windows. Verify [role separation](audit.md#role-builds) and pass every row of the [viewport trial](editor.md#viewport-trial) within limits set beforehand. | An editor dependency leaks into a shipped game or server, or any trial misses its limit or cannot run. Keep the check open until fixed ([D-18](decisions.md)). |
| ISO-01 | 3 | Guest, asset and compiler workers run under [OS restriction](runtime.md#guest-lifecycle-and-conformance) with no ambient file, network, process or device access. Memory, CPU and child-process limits are enforced from outside the worker, with more than one barrier on each platform. Hostile probes are refused. Every compile of a guest, at first start and when a worker is recreated, runs in the restricted worker under a wall-clock deadline and a memory limit set from outside it before the compile begins, and a module that passes validation but exceeds either limit is refused, its worker ends and none of its code runs. | A probe succeeds, restriction is unavailable and work still starts, or any guest runs in the host process. |
| CORE-01 | 4 | The [independence test](#core-game-independence) and every [boundary check](#wasm-gameplay-boundary) pass on the same platform binaries. | A Sandbox-only API, residual state, implicit fallback or native gameplay module appears. |
| FAIR-01 | 5 | Separate [fair-play](#fair-play) verdicts for server authority, anti-cheat and moderation review match declared outcomes for permitted and refused controls. | A denied action changes protected state, a permitted input is penalized, or a claim lacks evidence. Any row of the [coverage table](core.md#what-anti-cheat-covers) without a tested defense and stated limit fails the anti-cheat verdict. |

ISO-01 must pass before third-party content is admitted.

## First playable decision

This is LIVE-01. Before B joins and during the session, check the menu and
camera and move from the blank experience to movement on the same binaries.

For Stage 1, run the headless dedicated server, isolated worker and both graphical clients on Windows x64. Verify actual dedicated startup, worker operation, gameplay and clean shutdown with no window, graphics or audio initialization on the server. Use native Windows hardware for client rendering. Keep the separate test with no display or audio device available open for Windows release qualification ([D-30](decisions.md)). [D-25](decisions.md) defers Linux and mixed-OS runs to platform qualification. Keep those verdicts open in the launch matrix without blocking Stage 1. A headless pass provides no graphical evidence.

Stage 1 requires the [world and worker prerequisites](runtime.md#before-the-first-session) followed by a [live session](runtime.md#first-playable-session). Cover all four Windows and Linux client/server combinations for launch, including a mixed pair of clients on each server. Complete all nine desktop pairs with the required Apple silicon macOS follow-up. For each combination capture all of the following.

- One authoritative host advances Rapier at 60 Hz. Two distinct graphical clients join the same experience through Lightyear. The Rust guest runs in the live worker.
- Either player can move the same visible body. One controller wins contention. A real contact begins once per entry. At matching confirmed ticks, compare each player's position, ownership and counters with the values the [session policy](runtime.md#session-policy-for-the-test) permits that player to see. Values visible to both must agree.
- Removing movement permission or disabling the addon stops input-driven motion. An expired nonzero generation, bad second command and interrupted worker each leave no partial effect. Other work continues. Recovery and a fresh control succeed.
- Start A alone and commit movement before B first joins. Verify B receives the current position, owner and counters. Disconnect B, move again and require a fresh baseline on reconnect with no duplicate cues. Compare each recipient’s expected and actual observations at matching confirmed ticks.

For the Stage 1 [gameplay and simulator checks](runtime.md#first-playable-session),
record normal gameplay, disrupted gameplay and simulator readiness separately
([D-31](decisions.md)). Full transport qualification remains at R4.

This is an early subset of N2, R4 and PLAY-02. The construction yard, full SDK, Workshop and scale workloads have their own decisions.

**Run layout.** Require the [workspace multiplayer runner](../skills/tooling.md)
to use `experiences/movement/multiplayer` and a single UTC run name.
Keep `host.log`, `worker.log`, `client-a.log` and `client-b.log` together
under `.data/logs/`. Mirror the subject and run under `.data/testing/` for
scratch and `.data/validation/` for `result.json` and the tick comparison.
Follow [run history](../organization.md#run-history). Standalone
`addons/rust/movement` results are independent.

## Stage 1 completion

MAIN records `STAGE-1 COMPLETE` only after all required Windows LIVE-01
results, negative controls, independent review and the authorized handoff
are verified under the [stage rules](../team.md#stage-boundaries). Include
the accepted revision, artifact identities, Windows scope and evidence links
in the durable [results](results/). Missing proof keeps Stage 1 open.
The flag applies to those inputs only. It grants no SDK or Linux verdict.

## SDK foundation

After Stage 1 completion and explicit resume, require
[SDK-FOUNDATION](sdk-tests.md#sdk-foundation) before Stage 2 feature work.
Use the existing movement ABI v2, Windows toolchain and isolated worker.
For each of the nine languages, a creator edits a movement rule using
ordinary language conventions, builds and runs it with public tools, checks
the worker reply and corrects a deliberate mistake. Compare the observed
reply with an independent expectation. Record a separate verdict and
evidence for each language. Missing cases, inaccessible diagnostics or any
need to edit generated bindings, raw buffers or engine code block the checkpoint.

Keep the accepted movement fixtures intact. Recheck affected Stage 1 behavior
if shared inputs change. This checkpoint needs no editor, new public
exchange, N1 or N2. It gives no early credit for full live language parity,
the four installed starter tasks per language or later creator exercises.

## Mobile client parity

Android and iOS clients are required after the initial Windows and Linux release. Track each through three independent gates. The desktop launch order and the scope of the mobile products are in the [platform matrix](README.md#products-and-systems).

| Gate | Evidence needed | What leaves it open |
| --- | --- | --- |
| Build | Reproducible native application, target and toolchain identities, guest runtime dependencies and installable package for real devices. | Cross-compilation or a simulator alone. |
| Runtime | Run the same desktop packages for all nine languages with unchanged guest code, client-side behavior, SDK operations and equivalent protections. Compare outputs, negative cases, recovery and resource evidence. | Disabled calls, alternate addon source, server substitutes, missing worker isolation or a passing Rust example alone. |
| Distribution | Verify the actual release package and delivery model against the applicable store requirements at submission. Record review outcome, permitted content delivery, install, update and recovery for each proposed channel. | A local install, signed build, another storefront's decision or working device runtime alone. |

Author and package the fixtures with the desktop SDK. Exercise every applicable client operation on each mobile device without requiring a mobile editor. Record OS, device, package, language, realm, operation, immutable guest and release identities and target-specific cooked assets. Repeat the empty project, movement, gate, creator exercises, WESL families, UI, audio, saves and mixed play. Cover all three desktop server targets per mobile OS. On a fresh device with empty caches, [obtain published content directly](packages.md#distribution), reproduce the desktop lock and guest identities, and verify interrupted acquisition, update and recovery separately from runtime.

Test rotation, safe areas, cancelled gestures, soft-keyboard composition, native screen readers, audio interruption and route changes, suspend, memory pressure, interrupted downloads, permission loss, crash and reconnect. Missing client functionality blocks that platform. Mobile editor and server products remain uncommitted.

## Fair play

Record a separate verdict for server authority, WRECKSHOP-owned anti-cheat and moderation review. Include every supported desktop and mobile client, a mixed session, a headless server on each desktop OS, listen hosting, offline, LAN and direct play without Steam or external detection services. Test legitimate package replacements, permitted overrides and accessibility inputs. Confirm ordinary correction and guest faults stay distinguishable from confirmed findings. Require equivalent protections, appropriate review, privacy and redress. Daybreak owns sensitive qualification. Leave an unverified path pending.

Before qualification, Daybreak records the protected properties, trusted
actors, policy authorities, supported conditions and explicit limits for each
claim. Distinguish a cooperating host's failure from an untrusted operator,
and the trusted built-in authoring host from containment of creator Wasm guests.
Each finding identifies its rule and the authority responsible for review and
any sanction. Retain the confirmed protection requirements on every target.

Use matched permitted and refused controls for each property and role. A
permitted shared action commits once; a denied action leaves protected state
unchanged. Authorized mods and accessibility inputs remain usable. Compare
detection outcomes and review decisions against declared expected results
separately from command validation and guest containment. A parity verdict
names the properties compared and links their platform evidence. Missing
coverage leaves that claim pending.

## Native and guest foundation

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| N0 | 0 | Freeze all six pins, patches, lockfile, generators, actual tools, features, licenses, expected differences and recovery point. Follow [build readiness](audit.md#build-readiness) for clean and cached runs. Check available binaries per target now. Track future editor, server and template startup under N1, N4, R5 and REL-01. Freeze the [local patch list](../upstreams.md#local-patches) and [verify each available WRECKSHOP integration](delivery.md#dependency-validation) in its actual configuration. Fail on an unrecorded pin, tool, patch or missing product, or on a pin that differs from the checkout. Record installed library identities and a clean revision. |
| N0-REG | 0 | Replace EGP's registry repair with WRECKSHOP test discovery. Enumerate workspace, worker, addon and experience checks. A missing fixture fails. Changed inputs invalidate dependent evidence. Change a consumed header or schema and require the cached build to refresh. Fail on an unexplained addition, duplicate or omission against the [expected inventory](sdk-tests.md#define-the-expected-tests-first). An unrelated change preserves matching evidence. |
| R0 | 0 | Inventory actual consumers, startup, fixture ownership and exports. Transfer the old identity, impairment and rejoin scenarios. Use the [individual dispositions](coverage/fixtures.md) for 48 fixtures, 35 supporting inputs and 45 validation IDs. Decide each [inherited guest adapter](runtime.md#lessons-carried-from-egp-wasm). Preserve the archive separately. Fail if any consumer, fixture, supporting input or validation ID lacks a disposition. Keep reproducible comparisons outside deliverables. |
| 0A | 0 | Run the headless [world proof](runtime.md#before-the-first-session) with no content loader, addon framework or database of any kind. Test parent, cycle, detach, slot reuse, stale handles and fresh-epoch restore from an in-memory snapshot. Match logical state and event order across worker counts and verify clean shutdown. |
| N1 | 0–3 | Run each native product as it becomes available without a host CLR. Distinguish host build, prebuilt play and per-language source readiness. Omit one compiler. Only its source build should fail, with a remedy. Keep other builds, editor use and prebuilt guests working. Check the workspace tool resolver, exact compiler and warning flags, planned link inputs and prepared offline builds. A missing offline dependency is named and no source changes silently. Where hosted builds run ([D-12](decisions.md)), compare their feature graphs and registrations per role with local ones. |
| R1 | 0–3 | One owner per service. Check startup, shutdown, missing dependencies, private worker boundaries, and later real import and export. After an engine update, repeat the [affected WRECKSHOP checks](delivery.md#dependency-validation) through the platform, SDK and editor as each becomes available. |
| 0B-REF | 0–3 | Compare ABI v2 bytes, all eight grant masks, bounds, denied and stale cases, healthy peers and state. Start scalar. Compare grouped widths 1, 4 and 16 when implemented, including an invalid final record. The [stage 0 subset](delivery.md#first-run-and-parallel-work) covers all eight masks, bounds, rejection and recovery. Close the listed [worker gaps](runtime.md#lessons-carried-from-egp-wasm) by their stated checks. Hidden-field replies, replay and stale generations close with the stage 1 host validator. Use the `wreck_` exports ([D-15](decisions.md)). Record exact digests. Fail one guest and require its healthy peer and checkpoint to stay valid. Cover a Luau intent request and independently built C++ and managed guests. |
| N2 | 1–3 | Live Rust proof first. Require [staged usability](sdk-tests.md#creator-usability) and [binding change tests](sdk-tests.md#binding-changes) in all nine languages. Use the [binding checks](abi.md#binding-acceptance) for development wire and live behavior with a staged SDK. Then independently built C++, managed C# and Luau read the same object and commit the same authorized change once. Repeat for remaining languages. Include failure, memory, diagnostics, IPC and clean toolchain-free play. TOOL-01 and CREATOR-01 close installed-SDK checks. COMPAT-01 and V1-01 cover genuine prior-minor consumers when available. Record startup, peak memory, IPC and cancellation cost, error locations and owner differences per OS. |
| 0B-LAB | 3 | Build one matched nine-language scenario with headless, interactive and GPU observations. Compare contacts, reset, zero skipped owners, four views and cold and cached paths. Measure one through sixteen active stores of the same language for each language. Keep mixed-language, parked-store and wake results separate. EGP's seven- and eight-owner numbers stay historical. For the historical comparison use three fresh processes. Subtract the baseline from the first touched store, then divide the difference between sixteen touched stores and one by fifteen. Record seven samples of 65,536 ticks with 512 contacts in each process, and report the median of medians and the range. Keep these numbers out of engine budgets. Include real garbage collection, timing tails, failure, live bytes, install and transfer size and the parked-store case. Compare native builds separately and keep the historical eight-owner, 49-body comparison apart. |
| 0B-CS | 3 | Prove real .NET 11 or newer guest execution, GC, class libraries, project references, generic and virtual calls, collections and private state. Check reflection, exceptions, async and serialization separately. Measure and report incremental active private commit per owner. There is no 2 MiB requirement or target ([D-14](decisions.md)). Measure file size and first-use cost separately. Compare full and deferred first use, startup, peer progress and packaged play. |
| R2 | 2–3 | Qualify [Glaze for platform data](core.md#platform-data) using real documents, [queries, patches and binary conversions](libraries.md#glaze-and-world-data), malformed inputs and matched cold and warm cost. Verify migration and rollback before replacing current readers. Qualify [FastNoise2 and FastSIMD](core.md#terrain-and-procedural-textures) for terrain grids and procedural textures with seed, graph, CPU-path and seam checks. Run the [Landmass and Rerecast cases](runtime.md#character-navigation) headlessly. Verify the pinned Bevy graph, separate 2D meshes, 3D Rapier geometry, links, streaming, avoidance and actual displacement. Verify [3D textures](core.md#terrain-and-procedural-textures), rotating supports and [arithmetic profiles](bindings.md#fastnoise2-and-fastsimd). Test Opus separately. Verify one owner per service, standalone operation and clean export. Check generation identity and update the creator guidance. |
| R3 | 2–3 | Round-trip Blender imports, [compressed glTF and GLB](libraries.md#navigation-terrain-and-authoring), nested prefabs, scene overrides, cook, export, editing, stable IDs, cells, saves and recovery. Follow the [staged clean export](editor.md#first-import) and verify the installed artifact and dependency identities. Explain broken references and unsupported legacy projects. Reject duplicate body or tick owners. Cover isolated imports, undo, viewport, cache and rollback, then repeat R1 with these artifacts. |
| N3 | 2–4 | Rebuild relevant original physics, scene, save and network regressions on WRECKSHOP. Compare canonical events and authoritative replay. Restore a rotating support and a sleeping stack. Compare subsequent contact response with an uninterrupted control. Change collision data revision and timestep separately and check history invalidation and recovery. Carry forward behavior without a Godot compatibility loader. Replay recorded random streams and require the same results. Document each approved format change and block any unexplained divergence. |
| R4 | 1–3 | Prove the first live two-client exchange, then full Lightyear/Replicon behavior including input, loss, jitter, visibility, correction, replay, resync, reconnect and late join. Exercise both physics dimensions, [isolated rollback and local host behavior](runtime.md#correction-and-reconnect-checks) with a separate remote client. Compare guest-state prediction, correction and replay with canonical authority, including recipient-specific baselines and effects. Repeat at the declared supported load. PERF-01 measures the 128-session stretch workload independently. Historical Signal Recovery bot and entity counts provide no WAN evidence. Test loss, delay and duplication through a seeded UDP impairment proxy, owned by Testing & Validation, and keep its trace. Crash one client and rejoin it inside the connection timeout, then repeat with a clean leave. Check the [network protections](runtime.md#network-and-authority) before any hosting outside development. Cover input queues and check loaded dependencies for duplicate owners. |
| N4 | 5 | Start installed products and prebuilt guests on clean target machines without developer SDKs or host .NET. Match compiler, target, product role, feature graph, binary identity, loaded dependencies and child processes. Require a separately built dedicated artifact and a real headless start. Require no bridge or package-feed dependency, and keep guest compiler use isolated. |
| R5 | 3–5 | Installed templates, generators, SDK, imports, exports, help, examples and notices match the supported release. Retest clean and upgraded installations. Check Windows resource identity, version and branding on installed binaries. Include demos and manuals. |
| N5 | 5 | EGP's managed-host deletion is inapplicable. Verify that the native Rust platform loader is the sole gameplay integration with Bevy and its libraries. Keep authoring in the standalone native Rust editor with Bevy UI and Feathers. Creator packages contain no native modules or direct Bevy links. Authoring-only operations and tool runtimes are absent from gameplay products and exports. Keep the host CLR out of native products. Retain the managed guest SDK. Keep the managed guest examples and attribution. |
| R6 | 5 | For each actual removal, record consumers, replacement, behavioral differences, affected tests, installed contents, rollback and attribution. Recheck startup and upgrades on final artifacts. Record the restore path. Check links, licenses, generated files, stale upgrades, process cleanup and upstream fixes, and preserve authored content. |

## Gameplay, editor and services

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| PLAY-01 | 2–3 | Offline tiny game and separate tool install with Steam absent. Resolve local dependencies, stage an update and restart. Shuffle folders. Reject changed bytes, cycles, missing requirements, contradictory bounds and reversed dependencies. Refuse hostile and oversized content and native or executable archive paths under the [package limits](packages.md#one-package-model). Install every direct and transitive dependency offline. After restart compare the selected profile, lock, values, world and registrations. |
| PLAY-02 | 2–3 | First prove each C++ tool, C# sensor and Luau alarm independently through Wasm. Use a minimal public SDK Sandbox and a separate blank mode after movement. Two builders use the spawn menu, share, edit, undo, save, reopen and late-join a working hinge. Complete preview, dedicated and packaged development checks in stage 3. Begin handoff trials and record all three performance verdicts, including unavailable results. Repeat durability at supported load in STORE-02. Replace all five blank-mode providers with no Sandbox handler left. |
| PLAY-03 | 3 | Reuse one sensor in three experiences, remove the alarm and keep the gate and sensor working. Swap in a second author's compatible sensor without rebuilding the alarm or experience. Compare unchanged consumer digests and results in editor preview, dedicated play and packaged development builds in launcher and standalone modes. Prove [game and addon API calls](contracts.md#acceptance), including an addon-to-addon reply without a HUD, independent parts starting in dependency order despite shuffled discovery, and replacement without rebuilding consumers. Run the [inventory cases](service-boundary.md#inventory-acceptance-cases) assigned to PLAY-03. A genuine required startup cycle fails before any part of the cycle starts. OPS-03 covers distribution and REL-01 repeats the installed cases. Repeat the shared race and [remove its race-only dependency](core.md#build-an-original-game-from-the-installed-sdk). Verify eligibility in an open and a closed experience, independent pins, data-only packs and duplicate assemblies. Exercise [two-builder ownership, paste, undo and seat changes](runtime.md#from-movement-to-construction) and AI cancellation. Cover snapping and world cells. |
| PLAY-04 | 4 | Compare two modifier orders, then all six with three languages. Repeat a rejected operation 1,000 times without affecting a peer. Exercise duplicate requests, memory pressure, denied timer removal, revoked timers, missing packages, failed migration and recovery. Compare live and saved state independently. Run the [inventory cases](service-boundary.md#inventory-acceptance-cases) assigned to PLAY-04 and the [SDK contention test](sdk-tests.md#composition-and-compatibility). Match guest verdicts to independent observations through correction and replay with no duplicate effect. In the [contract fixture](contracts.md#acceptance), initialize a late HUD from the confirmed snapshot and verify stale events after reconnect or provider replacement cannot alter it. Cover empty and mixed stacks, worker death, a prior minor version and populated migrations. Compare world and durable state hashes separately. |
| PLAY-05 | 4 | After functional Workshop delivery, test empty-cache join, interrupted download, revision change, fresh process identities, save restore and same-server rejoin. Cancel during download and server startup separately. Separate [explicit offline world backup and restore](packages.md#saves-and-services) from reconnecting to the original authority. A profile-only import restores configuration without recovering world progress or replacing device preferences. Show an applicable unsupported-override notice before enable, automatic join or rejoin, and retain its details afterward. Check [second-device settings](packages.md#profiles-and-storage) and an [in-flight multiplayer preview reload failure](editor.md#creator-workflows). Installed play requires restart. Run the [retry after host transfer](service-boundary.md#inventory-acceptance-cases) case. Repeat on final packages after the Workshop retest. Cover a permitted exact fetch, blocked content and the waiting menu. A canceled join never reconnects by itself. |
| PLAY-06 | 5 | Install an SDK-authored map with a separately versioned prefab, material and gameplay provider. Test [missing dependencies, incompatible updates and rollback](editor.md#first-import). A second player syncs, changes the addon setting and plays without editor tools. Compare with tools present. Independently [build an original game](core.md#build-an-original-game-from-the-installed-sdk) using the [creator API](creator-api.md), without Sandbox or native host edits. Author its own camera and UI, join successfully through the accessible flow, and play the clean export on another machine. |
| CREATOR-01 | 3–5 | Ship reference, guides and running C01–C11 examples in all nine languages. Run each supported combination in the installed SDK. Record missing combinations explicitly. Require the complete TOOL-01 journey per language. Record all 99 language and exercise pairs, with evidence or a specific applicability decision for each. Repeat the [mixed-language composition fixture](sdk-tests.md#composition-and-compatibility) as a separate composition check. Ship generated reference and one-page guides. Compare expiry and registration results. |
| CREATOR-02 | 3–5 | Verify positive, denied, stale and duplicate cases in preview and actual packaged sessions. Include typed connections built without new code, cancellation and cycle limits. Require internal and independent external results from the [self-testing SDK addon suite](sdk-tests.md#two-independent-verdicts), including deliberately broken controls. Connect typed data to existing Wasm actions with cycle and expiry cases. With the required provider absent nothing dispatches, and once restored one dispatch occurs. |
| TOOL-01 | 3–5 | Pass the [36 starter cases](sdk-tests.md#creator-usability) and their failure controls through the installed editor and CLI. In each of the nine languages start from a clean installed SDK. Create a blank mode and tool, inspect a refusal, run two clients, diagnose a correction, profile a frame through the [WRECKSHOP diagnostics flow](diagnostics.md#acceptance), pack a map and service, install in a second profile and explain a failed fixture. Compare CLI and editor manifests, help and outputs. Exercise the [starter projects](core.md#make-the-separation-testable). Include the read-only state machine and behavior tree view. Use one project model in editor and CLI from creation through restore and a publishing rehearsal. |
| TOOL-02 | 3–5 | Run [Create → Install → Enable → Disable](editor.md#creator-workflows) with an authoring-only C++ tool compiled to Wasm and a separately toggled first-party helper. Exercise both through the same public authoring operations and versioned Wasm C ABI. Verify commands, panels, inspectors, gizmos, imports, undo and recovery through the [authoring guest cases](#authoring-guest-exercises). Match gameplay artifacts, public imports and outcomes in tool-free preview, client, standalone, listen and dedicated play. Include the [authoring realm separation](service-boundary.md#inventory-acceptance-cases) case. Cover ABI drift, a changed dependency closure, a cloned project that grants nothing and safe recovery. |
| TOOL-03 | 3–5 | Merge nested prefab edits by stable ID on Windows and Linux. Preserve order. Resolve a conflicting field, deletion, ambiguous move and binary change explicitly. Recover from dirty switching, lost remote and accidental discard. Verify renamed references. |
| UI-01 | 3–5 | Require results for [every editor surface](editor.md#creator-workflows), the [accessible first session](editor.md#accessible-first-session), scrolling inventory, moving world panel and multi-display Inspector. Test narration, localization, IME, scaling, focus, protected controls and the [viewport](editor.md#first-viewport). Trigger one action via prompt, panel and menu. Each invocation must dispatch once and restore a single valid input context. Complete the accessible join and observe the playable state as well as cancellation and recovery. Cover [client settings](packages.md#client-settings), their reset and migration, and [localization](packages.md#localization). Launch in English with every string ready for translation and one local player per client ([D-16 and D-17](decisions.md)). Cover docking and clipping. Reject executable markup and capture of protected surfaces. |
| STORE-01 | 2–3 | Prove [embedded DuckDB](packages.md#one-database-engine) offline across worlds, profiles, inventory, launcher and asset indexes. Verify single-world ownership, forced shutdown, full disk, stale revisions, lost reply, migration and clean backup restore. Interrupt publication during a cross-cell move. Restore exactly one object with its original stable ID and valid references. Repeat on each supported target. Replay a transfer after [receipt expiry](packages.md#saves-and-services) and require no additional effect. Use the same trace for the SQLite reference only. Save and restore typed state through the [public Wasm persistence operations](packages.md#public-persistence-operations). Migrate a pending timer and a dormant optional record and compare their restored behavior. Refuse links, path aliases, cross-package writes and writes over the durable quota. Verify a [restored backup](packages.md#backup-and-world-rollback). Upgrade the database engine from a backed-up file and recover when an older binary cannot read it. Reject absent generations and stale writers, and recover the launcher and asset indexes. |
| STORE-02 | 2–4 | Checkpoint DuckDB during construction and concurrent transfers. Interrupt between commit and response. Verify debit, credit and retry receipt together. Require zero duplicate or lost acknowledged operations at a declared concurrent load. Measure queue bounds, commit tails, memory, disk and restore cost. Prove the supported load before STORE-03. Record a separate PERF-01 storage trial when available. Contest a single inventory slot with concurrent writes. Reconcile one winning revision and its receipt without duplicate or lost credits. Rehearse an [audited world rollback](packages.md#backup-and-world-rollback) that keeps the discarded history. Lose the host's storage and recover within the [declared loss window](packages.md#backup-and-world-rollback). Permit a named co-administrator's rollback, then withdraw the right and refuse the next. Require a log entry for each. Measure queue age and tick tails against limits set beforehand, and repeat at the PERF-01 load when available. |
| STORE-03 | 4 | Use DuckDB through the owning Rust service. Exercise genuine concurrent hosted transactions, directory, issue and compatibility records, dashboards, profiling, analytics and reporting. Verify contention, failover, upgrade, outage, retry and restore under predeclared budgets. Exercise disjoint and competing writes in the owner process, lost replies and ownership transfer. Compare a fixed hosted trace with PostgreSQL and a pinned Quack trial separately. Neither is a second backend. Repeat the database engine upgrade and rollback on the hosted service. Exercise account data export and deletion under [D-05](decisions.md). Require client reconnect after failover. |
| SPEECH-01 | 2–5 | In stage 2 try spoken tool selection, captioning and cancellation during construction. In stage 4 measure accuracy, intelligibility, latency and cost. On the release candidate install both [sherpa-onnx English packs](packages.md#offline-speech) from local installation media or a pinned offline bundle with empty caches and no network. Test recognition, synthesis, rights, consent withdrawal, mute, missing packs, interruption and server independence. Refuse capture without consent. Check push-to-talk, the capture indicator and speech quotas. Measure false triggers on an accent and terminology corpus. Verify runtime and model rights. Use no cloud or CUDA, and start a dedicated server without audio. |

### Authoring guest exercises

Create tools against the WRECKSHOP SDK. Keep authoring activation explicit
and local. The native editor hosts the tool lifecycle separately from play.
The standard loader runs the selected project, its addons, resolved graph,
effective settings and profiles. Creator guests build without native
modules or Bevy links and use typed WRECKSHOP operations and diagnostics.
Authoring operations are unavailable in player and server contexts.
With optional tools disabled, verify the native core still opens a project,
handles window focus, edit, undo and save, displays a basic viewport,
manages extension discovery and recovery, and hands off standard Play.
Rust owns the Bevy integrations and diagnostic collection. Optional
analysis and editor UI use typed authoring operations. Any native
exception for bundled tooling needs a documented core responsibility.

- **Portable authoring output.** Use each representative tool to produce and preview ordinary WRECKSHOP project data or assets. Disable the tool, reopen and edit its output with stock tools, then recook and export. On a clean stock machine without either tool or an authoring cache, open the shared project and install and play the package. Verify the declared dependency closure, loaded artifacts and intended behavior under matched conditions. Require no tool dependency in the shared project or the gameplay export.
- **Independent first-party toggle.** Inventory bundled tools and distinguish optional tools from required core services. Start with both tools disabled and repeat in safe mode. Enable each tool with its own settings and dependencies. Disable and re-enable each independently, checking that pending callbacks stop, shared undo and unsaved edits survive, settings return and the other tool stays usable. Opening the same project on another machine leaves the tools inactive until local selection.
- **Inspect the loaded project.** Use an authoring guest to inspect the active WRECKSHOP project and addon configuration through typed views. Follow the [profiling flow](diagnostics.md#acceptance) from a known frame or tick through the capture and guest labels. Compare the reported graph, settings, package identities, realms and timing labels with independent observations of the actual session. Switch profiles and verify that observations follow the loaded session and that an earlier capture retains its own configuration.
- **Verify lifecycle and failure controls.** Compare real internal guest assertions with an independent external check of document state, loaded artifacts and output. Install with the tool inactive, enable it locally, then disable it with work pending and check for zero late edits and callbacks. Exercise incompatible version, safe mode and undo. Withdraw one real asset or dependency referenced by the tool’s standard output. With no tool or warm cache, require the stock cooker to identify the missing reference. A deliberately incorrect guest result must fail the external check. Verify authoring operation availability separately in editor, client and server contexts.

### Creator exercises

Each example ships an initial scene, expected state and events, required grants and a refused variation. Run as both a game and separate addon where the contract allows.

| Exercise | Positive outcome | Failure or edge case |
| --- | --- | --- |
| C01 | Change damage power in the Inspector. Apply one hit on entry and after re-entry | Resting contact, duplicates or missing contract cause no extra damage. |
| C02 | Health clamps, independent armor and one death across all six orders | Invalid values, unauthorized writes and replay cannot add a death. |
| C03 | Move and jump on a moving platform and reconcile | A jump event cannot read arbitrary input or change another motor. |
| C04 | Respawn after five simulated seconds. Save after two, restore and wait three | Reject stale, revoked and duplicate timers. Preserve player identity. |
| C05 | Two players touch one item in one tick. Consume the item and credit one winning inventory atomically | Retry after losing the reply. No second credit. A rejected inventory write leaves the item intact. |
| C06 | Door prompt follows keyboard and controller rebinding and closes later | Recheck obstruction, ownership and generation. A modal consumes the action. |
| C07 | Fire an attached weapon with a predicted cue and one server decision | Denied shots cause no extra effect. History stays server-side. |
| C08 | A Wasm behavior tree uses bounded sensing, [Landmass routes](runtime.md#character-navigation) and Rapier feedback. Test 2D and stacked 3D floors | In separate runs, lose the target mid-query and invalidate the route while the target remains. Each run must cancel and exit once, discard stale work and restore declared state while an unrelated agent continues. Reading health needs separate access. |
| C09 | Keep five wolves across active, reserved and dormant residents | Cell return, save and reload, racing spawners or denied prefabs cannot double the population. |
| C10 | Show authorized replicated health after save, restore and late join | No duplicate subscription, foreign private view or HUD-initiated world restore. |
| C11 | Persist an addon field, replicate it to an eligible peer and display it in a panel. Disable and restore the addon with its data | A different peer receives no private value. Clearing caches, changing settings or importing profiles preserves record ownership and data. |

## Distribution and operations

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| OPS-01 | 4 | Test offline, LAN, direct, listen and dedicated paths, guest and verified identity modes, and [pre-join information and voice transitions](packages.md#hosting-and-community). Compare a local listen player and remote player with dedicated play. Replace an old connection on rejoin. Test provider and relay loss, stale listings, invites, moderation, administration, privacy, reports, local suspension and cancellation during join in the development client. Repeat cancellation in the installed client for UI-01. Exercise [dedicated server operation](packages.md#dedicated-server-operation), administrator setup, demotion, retry and offline cases, and rechecked queued authority. Remote administration offers no shell, raw SQL or unrestricted file access. Invites and presence carry no private address or reusable credential. Check blocked friends, private sessions, private text kept from addons, appeals, sanction expiry and private report routing under [privacy rules](packages.md#privacy-and-personal-data). Minimize, background, sleep and resume a client in a live session. Block the direct path and join through the [WRECKSHOP relay](packages.md#hosting-and-community), then through an independent provider. Refuse a join below the [effective age rating](packages.md#age-ratings) and apply a moderator correction. Export and delete a test account, then confirm the deletion survives a restore. Remove Steam and WRECKSHOP services separately and block only the affected operations. |
| OPS-02 | 4 | Exercise [all four listen policies](packages.md#hosting-and-community) during grabs, welds, transfers and saves. Cover partitions, absent consent, no successor and returning owner. Lose a planned handoff reply and verify only the recorded term resumes writes. Refresh discovery and invalidate stale invites. Separately lose the host after a durable acknowledgment. Recover one transfer under crash-recoverable policies. Verify [bounded quiescence](packages.md#hosting-and-community) with a due timer and pending accepted work under normal, stalled and full storage. Never infer succession from elapsed time. Let two experiences choose different policies and successor rules, and require save and close when none is declared. Neither choice may let two hosts write. Retry one inventory request across a host transfer with no repeated effect. Keep separate results for save and close, planned handoff, automatic recovery and seamless standby. Require one history and a matching lock. Seamless standby allows no visible interruption or input loss. |
| OPS-03 | 3–4 | After local delivery, prove publication, update, subscriptions, activation, both collection modes, missing pins, opt-in recommendations, provider outages, interrupted submissions, private delivery, standalone play and permitted reuse. Close the functional check after PROFILE-02 for PLAY-05. Require packaged retesting under REL-01 after S5. Keep in-game subscribe separate from activation and reject partial changes. Skipped optional content downloads zero bytes. Refuse to list an unrated release. Reject hostile content, tampered packages and a blocked release under [publisher trust](packages.md#publisher-trust). Only the game is signed. Players and hosts learn of a blocked release when they next connect ([D-07](decisions.md)). |
| PROFILE-01 | 2–3 | Manual and shared dependencies survive disable. Test unused-package preview, cancel, late reuse, reinstall and settings. Reverse competing providers and verify one winner and unchanged unrelated features. Preserve [explicit profile intent](packages.md#profiles-and-storage) and verify optional integrations stay dormant until their actual dependencies resolve. Enable a higher-rated addon and verify the [age rating](packages.md#age-ratings) rises, then falls on removal. Reject tampered bytes and a changed publisher identity under [publisher trust](packages.md#publisher-trust). Keep manual, shared, inactive, recovery and live references and reinstall data. Compare settings across export and restart. The last eligible provider wins with stable ties and unchanged dependency order. |
| PROFILE-02 | 3 | Test cache scopes and outstanding readers. Follow, fork, cancel, compare, select changes and undo. A failed merge cannot alter either profile. Check 20 revisions plus last success. Cover matching and divergent caches and profile, package and global clears. A selected merge preserves other pins, values and order. |
| PROFILE-03 | 3–4 | Verify defaults, overrides and exact import before automatic changes. Change policy after staging. Restart twice. Test assigned server profile, failed activation, operator reassignment and matching rollback. Cover every profile origin, automatic defaults and inherited or held choices. A denied or canceled change mutates nothing live. |

## Graphics

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| S0 | 0–2 | Inventory actual Bevy pipelines, generated variants, devices and native reference captures for available products. Record missing editor and template paths and add their evidence as each product becomes available. Require complete inventory on release candidates. Record generated and embedded producers, registrations, routes, cameras, materials and drivers. |
| S1 | 2–3 | For each of the six shader families record WESL parser diagnostics independently of pipeline or device results. Validate source closure, layouts, resources and device limits. Check [package-scoped module identity](editor.md#pipeline-checks) using identical local WESL names in two packages. Reject missing imports, cycles, incompatible stages, excessive variants and failed processing. Validate independently of the compiler. Include cache entries from a wrong validator. When isolation is unavailable, block preview, thumbnail, cook and launch. Record program, grammar, tool, layouts and features on every supported target. Include wrong targets and interrupted workers. |
| S2 | 2–4 | Compare geometry, lighting, shadows, skinning, UI, sky, fog, particles, post effects and compute. Check motion, depth, HDR, transparency, synchronization and full dimensions. Include culling and indirect commands on the native backend at equal dimensions without synthesis. |
| S3 | 3–4 | Compare [external lightmap bakes and texture compression](editor.md#pipeline-checks) before and after a source change. Verify material previews, tools, gizmos, editor viewport, game UI and moving panels. Exercise WESL editing, highlighting, completion, errors and material preview. Match offline clean and incremental CLI and editor cooks after one import changes. Reject visual shader graphs and converters. Keep unrelated editor graph tools. Include the [editor preview and graph controls](editor.md#creator-workflows), such as animation timelines, skeleton guides, layered textures, pickers and graph navigation. Reject legacy and binary submissions. |
| S4 | 3–4 | Test [all six families](editor.md#shader-assets) as independent source packs and alongside every supported guest adapter. Resolve and validate source before starting guest code. In the zero-guest source-pack control, require the expected visual or compute effect with zero guest instances. Exercise native compute, typed handles, bounded dispatch, readback, cancellation, ownership, conflicting writes, protected overlays and total budgets. Repeat with a restarted cache. Preserve separate CPU and physical GPU results. Require a denial matrix and no client authority. |
| S5 | 5 | Compare each retained variant using predeclared tolerances, device and driver identity. Record CPU cache concurrency and the Linux-specific race check separately from physical GPU evidence. Test cold, warm and restart caches, stale in-flight writes, resize, lost device and recovery. Include cache corruption, clear during a write and policy change. |
| S6 | 5 | Replace Godot compiler retirement with a shipped-path audit. Verify the supported WESL path, no undeclared publisher binaries, no editor-only paths in gameplay and equal scene and output extents after resize. Exclude upscaling and synthesized frames in play and preview. Close on visual parity and the shipped-path audit. Run PERF-03 and PERF-04 afterward on the same artifacts and record the stretch verdicts under LAUNCH-01. Check links, obsolete flags, generated files and clean and stale installs. |

**Shader coverage.** Record each of the six families against one asset-only
pack and the nine guest language profiles. That gives 60 base cases per
graphical target before variants and failure inputs. Compare the clean cook, changed
import, warm use and process restart for each applicable path. An unsupported
required family stays open. Apply [the pipeline checks](editor.md#pipeline-checks)
and the same admission checks to every delivery form.

## Performance method

The following goals replace EGP's mandatory 120 FPS threshold with WRECKSHOP's **144 Hz stretch target** and treat the 128-player yard as a measured stretch goal. Keep three independent verdicts for server, normal client and crowded client. A goal is neither a frame limiter nor a supported minimum.

| EGP ID | Workload | Evidence |
| --- | --- | --- |
| PERF-01 | 128 independent sessions over real WAN, one visible yard, 25 distinct awake dynamic bodies per builder, 3,200 total, active cross-builder joints | Use eight dedicated modern CPU cores and 32 GB RAM. Run generators off the server. Verify negotiation, inputs, spawn, drag, rotate, weld, freeze, undo, contention, interest and replication. Track every body's identity each step. Replace deactivated bodies the same step. Exclude sleeping, static and kinematic filler. Reconcile scheduled and completed work per participant against the authoritative trace. A connected idle participant cannot satisfy the workload. |
| PERF-02 | 60 Hz server with 20% p99 headroom | Elapsed critical work including required waits, excluding intentional pacing. Nearest-rank p99 at one-based rank `ceil(0.99 × N)` must be at most `0.8 × (1000/60)` ms, about 13.33 ms. |
| PERF-03 | Normal play, movement, building, interactions and UI at maximum settings | Native 2560 × 1440 on the inherited Ryzen 7 7800X3D, Radeon RX 9070 XT, 32 GB reference PC. At least 99% of consecutive fully rendered frame intervals must meet `1000/144` ms, about 6.94 ms. |
| PERF-04 | Same graphical PC participating as one of the 128, with a separate dedicated server | Use the exact PERF-03 criterion. Correlate session, authority term and workload. Record independently even when the server target is missed. |
| PERF-05 | Repeat matched work on 1, 2, 4 and 8 available cores. Compare empty, one and mixed addons, many small and few large packages | Record throughput, CPU including workers, waits, memory, I/O, streaming, checkpoints, guest bursts, join costs, queue age and audio underruns. Compare completed actions, hashes and events. Report highest passing and first observed failing loads separately. Record simultaneous multithreading, affinity and speedup. Include disrupted joins, saves and UI or audio pressure, and keep failures and variability. Judge headroom on eight cores. Combine Rapier, network, streaming and checkpoints with guest bursts, alone and together, including idle and cold loads. Compare independent structures with a connected mechanism per builder. Measure cold, warm, interrupted and rolled-back joins by bytes, control latency, reuse and peak disk. Replay short world cycles and track retained handles, memory, checkpoint size, restore latency and stale state. Vary completion order and reject lost actions or divergent state. |

Predeclare build, content, trace, warmup, sample window, hardware and limits.
Each check's lead commits its numeric limits to Git before the first
measurement, and its reviewer accepts them. Unmeasured values are proposed
starting points. This includes 0B-LAB, SPEECH-01, PERF-05 and EDIT-01. Use unrounded comparisons and nonempty traces. Count on-time intervals with `100 × on_time >= 99 × total`. Record frame identity, local monotonic clocks, CPU, GPU, presentation, display refresh, repeated frames, synchronization, input latency, miss clusters, median, p95, p99, p99.9 and worst stalls. Keep upscaling, frame generation and automatic quality reduction out of native measurements.

Reconcile the authority's scheduled and completed ticks against monotonic
elapsed time and tick debt at both ends. Clients may slew or resynchronize
and record each shift. Trace accepted work past the sampling window to
completion. Record corrections, packet traffic, loss, latency, jitter,
rejected, deferred and dropped work. Growing backlog, fewer required actions,
a rate reduction, missing samples or a selected passing interval invalidates
the whole qualification run. Measure overload separately. Log each throttle,
cap, rate change and recovery interval. Restore 60 Hz first. Never remove a
stall from a measured run to make it pass. Keep a ledger of every stall
of at least one second with its interval, affected role, tick or frame,
impact and recovery. In the [injected one-second stall](runtime.md#one-authoritative-tick),
reconcile completed and outstanding ticks at 60 Hz and show debt returning
to zero without dropping work.

**Supported load.** Declare the player count, scene, active bodies, hardware,
network conditions and budgets before the run. Require the advertised 60 Hz
simulation at that load, no growing backlog and passing functional, recovery
and durability cases. Report the server's actual headroom. Keep the full
PERF-01 yard and PERF-02 headroom target separate. A miss there narrows the
claim. It cannot excuse a failure at the advertised load.

**Minimum client responsiveness.** Use normal-play measurements on each
proposed minimum hardware and settings profile to set measurable frame
pacing, input-to-visible-response and stall limits before qualification.
Publish the supported workload and profile. Require the matched release
candidate to meet those limits during movement, construction and UI use.
Record misses or missing results as open. The 144 Hz and 128-builder
stretch verdicts are separate.

**Capacity trials.** Begin with the construction build. Count real sessions,
load generators, humans and renderers separately, validate the generators, keep
impairment tests apart and repeat as features land. Raise body and joint
complexity on the same yard and network, and report the highest success, first
failure and observed bottleneck. Overload trials must recover automatically once
pressure lifts.

**Trace quality.** Predeclare firmware, display and network with the hardware.
Count only unique, complete frame intervals, verify GPU and presentation markers
and reject duplicate traces. Remove avoidable waits even after meeting a target.
Compare empty, single-owner and mixed-owner runs on matched revisions, inputs,
states, costs and execution paths.

## Release and compatibility

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| REL-01 | 5 | Native OS, CPU, memory, GPU, driver and display checks around proposed minimums. Verify signed provenance, notices and exact installed files. Use matched prebuilt templates for cross-export and run on the target OS. Compare changed chunks, transfer and installed bytes for one texture. Test clean and upgraded packages, disk exhaustion, interrupted transfer, corrupt cache, stale versions, repair and rollback. After S3–S5, repeat packaged OPS-03 and PLAY-05 including rollback. Test the three desktop products on Windows and Linux at launch, then Apple silicon macOS for its follow-up. Headless servers require no display, GPU or speech hardware. Match the staged, installed, launched and tested artifact identities to the release manifest. [Install a source-only WESL pack](#graphics) from a staged, controlled release through a normal profile. In the stock scripted game, verify the expected preview effect and the same WESL source identity. Record zero guest starts attributable to the pack. A controlled installation supplies the evidence without public publication. Refuse a tampered build and an unauthorized downgrade, including by rollback, under [security updates](packages.md#security-updates). Refuse a game build with a wrong signer and wrong extra files. Verify licenses. AVX2 and Vulkan 1.4 remain trials. Review engine advisories for the candidate. A missing lock entry for a selected feature blocks release. |
| REL-02 | 5 | Side-by-side editor, SDK and target templates. Offline use, explicit project upgrade, impacted projects before removal, [correlated project traces and reopened captures](diagnostics.md#capture-and-compare), clean teardown and redacted diagnostics with exact symbols. Repeat the [UI-01 first session and recovery journey](editor.md#accessible-first-session). Verify onboarding, examples, local help, search, redirects, release notes and displayed versions against the packaged API. Follow server and recovery guides from a clean installation. Retain versioned installation, migration and recovery guides for supported releases. Preview, redact, retain and delete [crash data and exports](diagnostics.md#crash-data-and-exports). Correlate frame, tick, physics, guest, queue, I/O and commit records. Check typed debug limits and both matching and missing symbols. Reject stale project copies, hidden host paths and wrong-platform exports. |
| COMPAT-01 | 2–4 | Start with the first versioned fixtures, retain the first genuine prior-minor consumer as soon as available and repeat on release artifacts. Keep previous-minor packages, populated saves, schema migrations, expected outputs, rollback and a decision for every gap. Rename a field while retaining its ID. Round-trip unknown optional data and reject unknown required fields before activation. Run packs built against the earlier shader import allowlist across an engine upgrade. |
| LAUNCH-01 | 5 | Require every applicable mandatory check to pass on matched final artifacts. A missing, failed, blocked, skipped or stale mandatory result blocks full launch. Record [separate performance verdicts](#release-decisions), supported limits, exceptions and platform follow-ups. No test authorizes publication. |
| V1-01 | 6 | After launch, prove supported stable ranges and migrations from the oldest promised versions. Test all advertised languages, unchanged prior guests, projects, assets, profiles and populated worlds. Verify interruption, retry, optional fields and no acknowledged loss. Require two independent consumers and a networked test for promotion, published deprecation notices and no ID reuse. |

Version transport, Wasm ABI, gameplay contracts, state schemas, shader profiles and asset formats independently. Promote an experimental operation after two independent consumers and one networked test. Never recycle IDs. Publish compatibility ranges, machine-readable differences, migration guides, deprecation periods and replacement examples.

After 1.0, rerun the affected compatibility, migration and recovery cases
for each same-major release candidate against retained unchanged guest
binaries and populated fixtures across the supported range. A current-SDK
rebuild cannot qualify an older binary. Block the affected release if an
advertised stable operation or supported migration regresses.

## Evidence rules

Record the check ID, source and pins, configuration, artifact, content and fixture identities and hashes, target, command, exit status, expected and observed behavior, samples, trace, diagnostics, costs, owner and gaps for each platform. Separate source, build, headless, worker, live host, GPU, multiplayer and installed results. A blocked, skipped, mismatched or missing check remains open. Use short targeted development checks. Retain EGP's distinction between routine tests and extended qualification for an actual public release. A release-mode build alone triggers neither a soak nor publication.

Write each durable record in `markdowns/plan/results/<check-id>.md`. The
check's lead writes it and someone who did not do the work reviews it. Count
expected, selected, executed and passing cases.

Use the [common launcher and folder rules](../organization.md#run-history). Keep raw runtime logs, scratch and receipts disposable. Keep fixture definitions and expected outcomes in Git. A release decision needs a durable record of the relevant revision, configuration, observed outcome and gaps outside the local run cache.

Tests and dry runs never publish. Compare save hashes and runtime hashes
separately. Prove that failing fixtures, missing inputs, timeouts and stale
caches give the correct exit status and message.

## Release decisions

Use the [per-check dependencies](delivery.md#qualification-order) and [named historical cases](coverage/fixtures.md) with this register. The WRECKSHOP stages and [release matrix](README.md#products-and-systems) determine when an outcome is due. A prototype can run before the dependencies for full qualification are ready. Keep the interim result narrow. No dependency on a future 128-player run should block testing two players now.

| Decision | Evidence to review together |
| --- | --- |
| Engine and SDK | N0 through N5, N0-REG, 0A, CORE-00, ISO-01, the three 0B checks and R0 through R6. Verify current pins, profiles, [Glaze qualification](core.md#platform-data), all nine guest adapters, actual installation and retirement evidence. |
| Editor and Git | EDIT-01, TOOL-01 through TOOL-03 and R5. Reopen a real clean project and reproduce the packaged creator and tool-free workflows. |
| Game and hosting | CORE-01, LIVE-01, all six PLAY checks, both CREATOR checks, C01–C11, COMPAT-01, all PROFILE and STORE checks, OPS-01, OPS-02, SPEECH-01 and the separate [fair-play decision](#fair-play) under FAIR-01. |
| Distribution | PLAY-01, OPS-03, all PROFILE checks and REL-01. Verify each enabled channel, private delivery and standalone play without Steam. |
| Graphics and UI | S0–S6 and UI-01. Require actual device and whole-surface results separately from source, parser, CPU race and headless checks. |
| Dedicated server | Verify 60 Hz, timing, tick backlog, accepted work and recovery at the supported load. Report PERF-01 and PERF-02 independently for the full stretch workload. |
| Ordinary client | Require the [minimum responsiveness check](#performance-method) on supported hardware. Report the separate PERF-03 maximum-quality stretch result. |
| Yard client | PERF-01 workload with PERF-04 observations from the matching session. No substitution of normal-play results. |
| Release integrity | REL-01, REL-02 and affected final-artifact reruns including correct upgrades, feature exclusions, source and redistribution records. |

Pass all mandatory checks for the claimed launch products, including the
[Wasm boundary](#wasm-gameplay-boundary), all four listen policies,
offline standalone play, both English speech directions, full Workshop
delivery, the editor, accessibility and applicable defensive requirements.
Include the [stock-machine authoring portability proof](#authoring-guest-exercises).
Require applicable PERF-05 scaling evidence at supported scope, separate from
full-yard scaling. Require server, ordinary-client and yard-client
verdicts from the first network build through final packaging. Label each
stretch result passed, missed, invalid or unavailable, with its evidence
or reason. Only a valid passing run can support the corresponding claim.
A 128-builder or 144 Hz shortfall alone does not block a release that
passes every mandatory check at its declared supported load.

**Release sequence.** A labeled development build states its scope, omissions and tested limits. The same authority, privacy, integrity and isolation rules apply to features it offers. Initial public launch covers Windows and Linux client, editor and dedicated server, including actual native graphics on both OSes and the four client/server pairs. Current Windows hardware work and Linux CPU and headless checks leave Linux graphics unverified. Do not require Linux software rendering in this phase.

Repeat applicable gates for all Apple silicon Mac products, with Metal graphics and a genuinely headless server. Cover the nine desktop pairs. Android and iOS each need the [three mobile checks](#mobile-client-parity) plus six mobile-to-desktop pairs across the two clients. Track each follow-up independently without setting a date or adding it to initial launch. Only desktop products include the editor and dedicated server commitment. A platform cannot claim support based on another platform's result.

**Before a release decision.** Record the exact candidate, artifacts, expected job set, selected and executed checks, scope, accountable owner, reviewer, outcome, failures, exclusions and recovery point. Include clean and upgraded installs, native version identities, enabled features, symbols, templates and notices. Use the same first-game, cross-experience addon, Git, editor tool, offline, server and recovery examples for the manual, packaged help and website preview. Show current versions and keep old references distinct. Verify examples and search results against that release. A site preview, build or dry run confers no publishing authority.

Assign owners for host operations, support, abuse review, service cost, provider access, incident response and release recovery. Set data retention, access and cost limits before service trials. Evaluate outage, capacity, queue pressure, repair and data recovery on matching workloads. Keep diagnostics local by default. Preview and redact before explicit disclosure. Daybreak owns sensitive review. Keep manual verified platform delivery until a separate update service is qualified. Addon synchronization has its own policy.

**1.0** requires a later decision under V1-01. Retain the last eligible pre-1.0 guest binaries and the oldest promised versions of authored projects, assets, profiles, saved worlds and per-package data. Rehearse ordered migrations twice on copies. Verify denial, unknown optional data, interruption, retry, restoration and preservation of every acknowledged write. Compare public operations and observable behavior for each SDK. Issue the stable ranges, fixture versions, machine-readable changes and migration guidance together.
