# WRECKSHOP acceptance register

[Plan](README.md) · [Evidence baseline](audit.md) · [Runtime](runtime.md) · [Editor](editor.md) · [Operations](packages.md)

This register maps the **57 checks** in EGP's acceptance matrix to WRECKSHOP.
Use the [check order and owners](delivery.md) to find prerequisites and the
[delivery stages](README.md#delivery-order) to time the work. A range covers
the first trial through functional qualification. A successful trial qualifies
only the path exercised. Repeat every applicable mandatory case on the final
artifacts. The [source map](coverage/acceptance.md) and [fixture index](coverage/fixtures.md)
supply additional required cases. **All new runtime and release proofs remain pending.**

## Core game independence

The [experience switching test](core.md#make-the-separation-testable) is specific to WRECKSHOP. In stage 0, start an empty project without installed Sandbox files. In stage 1, load movement on the same platform. In stages 2–3, install Sandbox through the public package path, replace a tool, use its underlying operation from a second experience and return to an empty project. Compare the platform executable identities, loaded dependencies, entity counts, input bindings, worker instances and outstanding jobs. Require no Sandbox-only API, residual state or implicit fallback.

## Wasm gameplay boundary

Verify the [gameplay boundary](core.md#wasm-gameplay-boundary) and [module ownership](bindings.md#module-ownership) from the same source revision. Match shared contracts, package identities and equivalent outcomes across editor play, packaged clients and dedicated servers. Record each role’s own feature graph, executable, realm, ABI version, dependencies, service registrations and effects. A headless server must not inherit the editor or rendering stack. Retain movement v2 bytes and behavior as the regression control.

| Check | Expected result |
| --- | --- |
| Sandbox and creator parity | Install Sandbox and an independently authored experience through the same package path. Run an unchanged shared gameplay guest in both and compare equivalent public ABI calls, results and committed effects. All executable experience, mode and addon logic runs as Wasm guests, including first-party logic. The native Rust platform loader alone connects gameplay to Bevy and its libraries. Verify that the package format disallows native gameplay modules and that data, assets and WESL use their respective payload paths. |
| Remove and re-add a service | Build a configuration with one reusable Rust service omitted, then rebuild with it restored. Verify its absence and return in the dependency graph and at runtime. The restored service has one Rust owner and one implementation. Trace bindings to that owner, prove the behavior through the existing Bevy plugin or a thin adapter, then exercise the public Wasm C ABI. Pure authoring functions can be tested without a Bevy plugin. |
| Required and optional features | With the service omitted, a package that requires it reports the missing feature and leaves the active composition intact. A package that declares it optional starts, reports that the feature is unavailable and still runs independent operations. Restore the service and repeat both cases through the normal package path. |
| Duplicate dependencies | Resolve two consumers that share the same compatible service dependency. Verify one dependency identity, one service registration and one effect per accepted request. Conflicting required versions report a resolution failure before activation. |
| Guest-free control | Start and exit a blank experience with no Sandbox or guest modules installed. Exercise the platform menu, camera and session lifecycle. Verify zero guest instances, zero package gameplay callbacks and no implicit substitution of a built-in mode. |

Apply the [binding checks](abi.md#binding-acceptance) to each public feature.
Require a working creator example, cross-language results and measured costs
alongside the existing movement, creator and packaged SDK checks.

## First playable decision

Run the first graphical pair on Windows hardware. Next use Linux for CPU, worker, headless server and protocol checks, including Windows clients against a Linux host when available. Keep Linux wgpu, Vulkan and frame results pending. Do not require software Vulkan now or count a headless result as graphical evidence. Apply the same rule to every later graphics target.

Stage 1 requires the [world and worker prerequisites](runtime.md#before-the-first-session) followed by a [live session](runtime.md#first-playable-session). Cover all four Windows and Linux client/server combinations for launch, including a mixed pair of clients on each server. Complete all nine desktop pairs with the required Apple silicon macOS follow-up. For each combination capture all of the following.

- One authoritative host advances Rapier at 60 Hz. Two distinct graphical clients join the same experience through Lightyear. The Rust guest runs in the live worker.
- Either player can move the same visible body. One controller wins contention. A real contact begins once per entry. Positions, ownership and counters agree at matching confirmed ticks.
- Removing movement permission or disabling the addon stops input-driven motion. An expired nonzero generation, bad second command and interrupted worker each leave no partial effect. Other work continues. Recovery and a fresh control succeed.
- Rejoin delivers current state, with no duplicate cues. Include the test inputs, expected outcomes, actual host and client observations and all outstanding differences.

This is an early subset of N2, R4 and PLAY-02. The construction yard, full SDK, Workshop and scale workloads have their own decisions.

**Planned run layout.** Give the future multiplayer runner the subject `experiences/movement/multiplayer` and one UTC run name such as `2026-12-27_15-10-00-two-clients`. Keep `host.log`, `worker.log`, `client-a.log` and `client-b.log` loose in that run under `.data/logs/`. Mirror the subject and run under `.data/testing/` for scratch and `.data/validation/` for `result.json` and the tick comparison. Register the subject with the common run and retention helpers. Keep standalone `addons/rust/movement` results independent.

## Mobile client parity

Android and iOS clients are required after the initial Windows and Linux release. Track each through three independent gates. The desktop launch order and the scope of the mobile products are in the [platform matrix](README.md#products-and-systems).

| Gate | Evidence needed | What leaves it open |
| --- | --- | --- |
| Build | Reproducible native application, target and toolchain identities, guest runtime dependencies and installable package for real devices. | Cross-compilation or a simulator alone. |
| Runtime | Run the same desktop packages for all eleven languages with unchanged guest code, client-side behavior, SDK operations and equivalent protections. Compare outputs, negative cases, recovery and resource evidence. | Disabled calls, alternate addon source, server substitutes, missing worker isolation or a passing Rust example alone. |
| Distribution | Verify the actual release package and delivery model against the applicable store requirements at submission. Record review outcome, permitted content delivery, install, update and recovery for each proposed channel. | A local install, signed build, another storefront's decision or working device runtime alone. |

Author and package the fixtures with the desktop SDK. Exercise every applicable client operation on each mobile device without requiring a mobile editor. Record OS, device, package, language, realm, operation, immutable guest and release identities and target-specific cooked assets. Repeat the empty project, movement, gate, creator exercises, WESL families, UI, audio, saves and mixed play. Cover all three desktop server targets per mobile OS.

Test rotation, safe areas, cancelled gestures, soft-keyboard composition, native screen readers, audio interruption and route changes, suspend, memory pressure, interrupted downloads, permission loss, crash and reconnect. Missing client functionality blocks that platform. Mobile editor and server products remain uncommitted.

## Fair play

Record a separate verdict for server authority, WRECKSHOP-owned anti-cheat and moderation review. Include every supported desktop and mobile client, a mixed session, a headless server on each desktop OS, listen hosting, offline, LAN and direct play without Steam or external detection services. Test legitimate package replacements, permitted overrides and accessibility inputs. Confirm ordinary correction and guest faults stay distinguishable from confirmed findings. Require equivalent protections, appropriate review, privacy and redress. Daybreak owns sensitive qualification. Leave an unverified path pending.

## Native and guest foundation

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| N0 | 0 | Freeze all six pins, patches, lockfile, generators, actual tools, features, licenses, expected differences and recovery point. Follow [build readiness](audit.md#build-readiness) for clean and cached runs. Check available binaries per target now. Track future editor, server and template startup under N1, N4, R5 and REL-01. |
| N0-REG | 0 | Replace EGP's registry repair with WRECKSHOP test discovery. Enumerate workspace, worker, addon and experience checks. A missing fixture fails. Changed inputs invalidate dependent evidence. |
| R0 | 0 | Inventory actual consumers, startup, fixture ownership and exports. Transfer the old identity, impairment and rejoin scenarios. Use the [individual dispositions](coverage/fixtures.md) for 48 fixtures, 35 supporting inputs and 45 validation IDs. Preserve the archive separately. |
| 0A | 0 | Headless parent, cycle, detach, slot reuse, stale handle and fresh-epoch restore. Match logical state and event order across worker counts and verify clean shutdown. |
| N1 | 0–3 | Run each native product as it becomes available without a host CLR. Distinguish host build, prebuilt play and per-language source readiness. Omit one compiler. Only its source build should fail, with a remedy. Keep other builds, editor use and prebuilt guests working. |
| R1 | 0–3 | One owner per service. Check startup, shutdown, missing dependencies, private worker boundaries, and later real import and export. |
| 0B-REF | 0–3 | Compare ABI v2 bytes, all eight grant masks, bounds, denied and stale cases, healthy peers and state. Start scalar. Compare grouped widths 1, 4 and 16 when implemented, including an invalid final record. |
| N2 | 1–3 | Live Rust proof first. Follow the [binding acceptance cases](abi.md#binding-acceptance). Then independently built C++, managed C# and Luau read the same object and commit the same authorized change once. Repeat for remaining languages. Include failure, memory, diagnostics, IPC and clean toolchain-free play. |
| 0B-LAB | 3 | Build one matched eleven-language scenario with headless, interactive and GPU observations. Compare contacts, reset, skipped owners, four views, cold and cached paths, one and sixteen active stores, parking and wake. EGP's seven- and eight-owner numbers stay historical. |
| 0B-CS | 3 | Prove real .NET 11 or newer guest execution, GC, class libraries, project references, generic and virtual calls, collections and private state. Check reflection, exceptions, async and serialization separately. Compare incremental active private commit against EGP's 2 MiB trial target. Measure file size and first-use cost separately. |
| R2 | 2–3 | Qualify [Glaze for platform data](core.md#platform-data) using real documents, [queries, patches and binary conversions](libraries.md#glaze-and-world-data), malformed inputs and matched cold and warm cost. Verify migration and rollback before replacing current readers. Qualify [FastNoise2 and FastSIMD](core.md#terrain-and-procedural-textures) for terrain grids and procedural textures with seed, graph, CPU-path and seam checks. Run the [Landmass and Rerecast cases](runtime.md#character-navigation) headlessly. Verify the pinned Bevy graph, separate 2D meshes, 3D Rapier geometry, links, streaming, avoidance and actual displacement. Verify [3D textures](core.md#terrain-and-procedural-textures), rotating supports and [arithmetic profiles](bindings.md#fastnoise2-and-fastsimd). Test Opus separately. Verify one owner per service, standalone operation and clean export. |
| R3 | 2–3 | Round-trip Blender imports, [compressed glTF and GLB](libraries.md#navigation-terrain-and-authoring), nested prefabs, scene overrides, cook, export, editing, stable IDs, cells, saves and recovery. Explain broken references and unsupported legacy projects. |
| N3 | 2–4 | Rebuild relevant original physics, scene, save and network regressions on WRECKSHOP. Compare canonical events and authoritative replay. Restore a rotating support and a sleeping stack. Compare subsequent contact response with an uninterrupted control. Carry forward behavior without a Godot compatibility loader. |
| R4 | 1–3 | Prove the first live two-client exchange, then full Lightyear/Replicon behavior including input, loss, jitter, visibility, correction, replay, resync, reconnect and late join. Exercise both physics dimensions, [isolated rollback and local host behavior](runtime.md#correction-and-reconnect-checks) and a separate remote client. Repeat at the declared supported load. PERF-01 measures the 128-session stretch workload independently. Historical Signal Recovery bot and entity counts provide no WAN evidence. |
| N4 | 5 | Start installed products and prebuilt guests on clean target machines without developer SDKs or host .NET. Match compiler, target, product role, feature graph, binary identity, loaded dependencies and child processes. Require a separately built dedicated artifact and a real headless start. |
| R5 | 3–5 | Installed templates, generators, SDK, imports, exports, help, examples and notices match the supported release. Retest clean and upgraded installations. |
| N5 | 5 | EGP's managed-host deletion is inapplicable. Verify that the native Rust platform loader is the sole gameplay integration with Bevy and its libraries. Game, launcher, server, worker and gameplay exports contain no package-provided native gameplay modules, native editor tool loading or host CLR. Retain the managed guest SDK. |
| R6 | 5 | For each actual removal, record consumers, replacement, behavioral differences, affected tests, installed contents, rollback and attribution. Recheck startup and upgrades on final artifacts. |

## Gameplay, editor and services

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| PLAY-01 | 2–3 | Offline tiny game and separate tool install with Steam absent. Resolve local dependencies, stage an update and restart. Shuffle folders. Reject changed bytes, cycles, missing requirements, contradictory bounds and reversed dependencies. |
| PLAY-02 | 2–3 | First prove each C++ tool, C# sensor and Luau alarm independently through Wasm. Use a minimal public SDK Sandbox and a separate blank mode after movement. Two builders use the spawn menu, share, edit, undo, save, reopen and late-join a working hinge. Complete preview, dedicated and packaged development checks in stage 3. Begin handoff trials and record all three performance verdicts, including unavailable results. Repeat durability at supported load in STORE-02. |
| PLAY-03 | 3 | Reuse one sensor in three experiences, remove the alarm and keep the gate and sensor working. Swap in a second author's compatible sensor without rebuilding the alarm or experience. Compare unchanged consumer digests and results in editor preview, dedicated play and packaged development builds in launcher and standalone modes. OPS-03 covers distribution and REL-01 repeats the installed cases. Repeat the shared race, closed-mode refusal, independent pins, data-only packs and duplicate assemblies. Exercise [two-builder ownership, paste, undo and seat changes](runtime.md#from-movement-to-construction) and AI cancellation. |
| PLAY-04 | 4 | Compare two modifier orders, then all six with three languages. Repeat a rejected operation 1,000 times without affecting a peer. Exercise duplicate requests, memory pressure, denied timer removal, revoked timers, missing packages, failed migration and recovery. Compare live and saved state independently. |
| PLAY-05 | 4 | After functional Workshop delivery, test empty-cache join, interrupted download, revision change, fresh process identities, save restore and same-server rejoin. Cancel during download and server startup separately. Check [second-device settings](packages.md#profiles-and-storage) and an [in-flight multiplayer preview reload failure](editor.md#creator-workflows). Installed play requires restart. Repeat on final packages after the Workshop retest. |
| PLAY-06 | 5 | Install an SDK-authored map with a separately versioned prefab, material and gameplay provider. Test [missing dependencies, incompatible updates and rollback](editor.md#first-import). A second player syncs, changes the addon setting and plays without editor tools. Compare with tools present. |
| CREATOR-01 | 3–5 | Ship reference, guides and running C01–C11 examples in all eleven languages. Run each supported combination in the installed SDK. Record missing combinations explicitly. Require the complete TOOL-01 journey per language. Record all 121 language and exercise pairs, with evidence or a specific applicability decision for each. |
| CREATOR-02 | 3–5 | Verify positive, denied, stale and duplicate cases in preview and actual packaged sessions. Include typed connections built without new code, cancellation and cycle limits. |
| TOOL-01 | 3–5 | In each of the eleven languages start from a clean installed SDK. Create a blank mode and tool, inspect a refusal, run two clients, diagnose a correction, profile a frame, pack a map and service, install in a second profile and explain a failed fixture. Compare CLI and editor manifests, help and outputs. Exercise the [starter projects](core.md#make-the-separation-testable). |
| TOOL-02 | 3–5 | Run [Create → Install → Enable → Disable](editor.md#creator-workflows) for a native C++ authoring tool, command, panel and inspector in the standalone editor on two workstations. Verify inert discovery, approval, incompatible update, safe mode and undo. Compare tool-free preview, export, client, standalone, listen and dedicated results, public gameplay APIs and imports. Editor play uses the same Wasm gameplay path as packaged play. |
| TOOL-03 | 3–5 | Merge nested prefab edits by stable ID on Windows and Linux. Preserve order. Resolve a conflicting field, deletion, ambiguous move and binary change explicitly. Recover from dirty switching, lost remote and accidental discard. Verify renamed references. |
| UI-01 | 3–5 | Require results for [every editor surface](editor.md#creator-workflows), the [accessible first session](editor.md#accessible-first-session), scrolling inventory, moving world panel and multi-display Inspector. Test narration, localization, IME, scaling, focus, protected controls and the [viewport](editor.md#first-viewport). Trigger one action via prompt, panel and menu. Each invocation must dispatch once and restore a single valid input context. |
| STORE-01 | 2–3 | Prove [embedded DuckDB](packages.md#one-database-engine) offline across worlds, profiles, inventory, launcher and asset indexes. Verify single-world ownership, forced shutdown, full disk, stale revisions, lost reply, migration and clean backup restore. Interrupt publication during a cross-cell move. Restore exactly one object with its original stable ID and valid references. Repeat on each supported target. Replay a transfer after [receipt expiry](packages.md#saves-and-services) and require no additional effect. Use the same trace for the SQLite reference only. |
| STORE-02 | 2–4 | Checkpoint DuckDB during construction and concurrent transfers. Interrupt between commit and response. Verify debit, credit and retry receipt together. Require zero duplicate or lost acknowledged operations at a declared concurrent load. Measure queue bounds, commit tails, memory, disk and restore cost. Prove the supported load before STORE-03. Record a separate PERF-01 storage trial when available. |
| STORE-03 | 4 | Use DuckDB through the owning Rust service. Exercise genuine concurrent hosted transactions, directory, issue and compatibility records, dashboards, profiling, analytics and reporting. Verify contention, failover, upgrade, outage, retry and restore under predeclared budgets. Exercise disjoint and competing writes in the owner process, lost replies and ownership transfer. Compare a fixed hosted trace with PostgreSQL and a pinned Quack trial separately. Neither is a second backend. |
| SPEECH-01 | 2–5 | In stage 2 try spoken tool selection, captioning and cancellation during construction. In stage 4 measure accuracy, intelligibility, latency and cost. On the release candidate install both [sherpa-onnx English packs](packages.md#offline-speech) from local installation media or a pinned offline bundle with empty caches and no network. Test recognition, synthesis, rights, consent withdrawal, mute, missing packs, interruption and server independence. |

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
| C08 | A Wasm behavior tree uses bounded sensing, [Landmass routes](runtime.md#character-navigation) and Rapier feedback. Test 2D and stacked 3D floors | Lose the target mid-query, cancel and exit once. Discard stale work and restore declared state. Reading health needs separate access. |
| C09 | Keep five wolves across active, reserved and dormant residents | Cell return, save and reload, racing spawners or denied prefabs cannot double the population. |
| C10 | Show authorized replicated health after save, restore and late join | No duplicate subscription, foreign private view or HUD-initiated world restore. |
| C11 | Persist an addon field, replicate it to an eligible peer and display it in a panel. Disable and restore the addon with its data | A different peer receives no private value. Clearing caches, changing settings or importing profiles preserves record ownership and data. |

## Distribution and operations

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| OPS-01 | 4 | Test offline, LAN, direct, listen and dedicated paths, guest and verified identity modes, and [pre-join information and voice transitions](packages.md#hosting-and-community). Compare a local listen player and remote player with dedicated play. Replace an old connection on rejoin. Test provider and relay loss, stale listings, invites, moderation, administration, privacy, reports, local suspension and cancellation during join in the development client. Repeat cancellation in the installed client for UI-01. |
| OPS-02 | 4 | Exercise [all four listen policies](packages.md#hosting-and-community) during grabs, welds, transfers and saves. Cover partitions, absent consent, no successor and returning owner. Lose a planned handoff reply and verify only the recorded term resumes writes. Refresh discovery and invalidate stale invites. Separately lose the host after a durable acknowledgment. Recover one transfer under crash-recoverable policies. |
| OPS-03 | 3–4 | After local delivery, prove publication, update, subscriptions, activation, both collection modes, missing pins, opt-in recommendations, provider outages, interrupted submissions, private delivery, standalone play and permitted reuse. Close the functional check after PROFILE-02 for PLAY-05. Require packaged retesting under REL-01 after S5. |
| PROFILE-01 | 2–3 | Manual and shared dependencies survive disable. Test unused-package preview, cancel, late reuse, reinstall and settings. Reverse competing providers and verify one winner and unchanged unrelated features. |
| PROFILE-02 | 3 | Test cache scopes and outstanding readers. Follow, fork, cancel, compare, select changes and undo. A failed merge cannot alter either profile. Check 20 revisions plus last success. |
| PROFILE-03 | 3–4 | Verify defaults, overrides and exact import before automatic changes. Change policy after staging. Restart twice. Test assigned server profile, failed activation, operator reassignment and matching rollback. |

## Graphics

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| S0 | 0–2 | Inventory actual Bevy pipelines, generated variants, devices and native reference captures for available products. Record missing editor and template paths and add their evidence as each product becomes available. Require complete inventory on release candidates. |
| S1 | 2–3 | For each of the six shader families record WESL parser diagnostics independently of pipeline or device results. Validate source closure, layouts, resources and device limits. Check [package-scoped module identity](editor.md#pipeline-checks) using identical local WESL names in two packages. Reject missing imports, cycles, incompatible stages, excessive variants and failed processing. |
| S2 | 2–4 | Compare geometry, lighting, shadows, skinning, UI, sky, fog, particles, post effects and compute. Check motion, depth, HDR, transparency, synchronization and full dimensions. |
| S3 | 3–4 | Compare [external lightmap bakes and texture compression](editor.md#pipeline-checks) before and after a source change. Verify material previews, tools, gizmos, editor viewport, game UI and moving panels. Exercise WESL editing, highlighting, completion, errors and material preview. Match offline clean and incremental CLI and editor cooks after one import changes. Reject visual shader graphs and converters. Keep unrelated editor graph tools. |
| S4 | 3–4 | Test [all six families](editor.md#shader-assets) as independent source packs and alongside every supported guest adapter. Resolve and validate source before starting guest code. Exercise native compute, typed handles, bounded dispatch, readback, cancellation, ownership, conflicting writes, protected overlays and total budgets. Repeat with a restarted cache. Preserve separate CPU and physical GPU results. |
| S5 | 5 | Compare each retained variant using predeclared tolerances, device and driver identity. Record CPU cache concurrency and the Linux-specific race check separately from physical GPU evidence. Test cold, warm and restart caches, stale in-flight writes, resize, lost device and recovery. |
| S6 | 5 | Replace Godot compiler retirement with a shipped-path audit. Verify the supported WESL path, no undeclared publisher binaries, no editor-only paths in gameplay and equal scene and output extents after resize. Exclude upscaling and synthesized frames in play and preview. Rerun final visual and performance checks. |

**Shader coverage.** Record each of the six families against one asset-only
pack and the eleven guest language profiles. That gives 72 base cases per
graphical target before variants and failure inputs. A shared interpreter
does not cover both callers automatically. Compare the clean cook, changed
import, warm use and process restart for each applicable path. An unsupported
required family stays open. Apply [the detailed cases](coverage/shaders.md)
and the same admission checks to every delivery form.

## Performance method

The following goals replace EGP's mandatory 120 FPS threshold with WRECKSHOP's **144 Hz stretch target** and treat the 128-player yard as a measured stretch goal. Keep three independent verdicts for server, normal client and crowded client. A goal is neither a frame limiter nor a supported minimum.

| EGP ID | Workload | Evidence |
| --- | --- | --- |
| PERF-01 | 128 independent sessions over real WAN, one visible yard, 25 distinct awake dynamic bodies per builder, 3,200 total, active cross-builder joints | Use eight dedicated modern CPU cores and 32 GB RAM. Run generators off the server. Verify negotiation, inputs, spawn, drag, rotate, weld, freeze, undo, contention, interest and replication. Track every body's identity each step. Replace deactivated bodies the same step. Exclude sleeping, static and kinematic filler. |
| PERF-02 | 60 Hz server with 20% p99 headroom | Elapsed critical work including required waits, excluding intentional pacing. Nearest-rank p99 at one-based rank `ceil(0.99 × N)` must be at most `0.8 × (1000/60)` ms, about 13.33 ms. |
| PERF-03 | Normal play, movement, building, interactions and UI at maximum settings | Native 2560 × 1440 on the inherited Ryzen 7 7800X3D, Radeon RX 9070 XT, 32 GB reference PC. At least 99% of consecutive fully rendered frame intervals must meet `1000/144` ms, about 6.94 ms. |
| PERF-04 | Same graphical PC participating as one of the 128, with a separate dedicated server | Use the exact PERF-03 criterion. Correlate session, authority term and workload. Record independently even when the server target is missed. |
| PERF-05 | Repeat matched work on 1, 2, 4 and 8 available cores. Compare empty, one and mixed addons, many small and few large packages | Record throughput, CPU including workers, waits, memory, I/O, streaming, checkpoints, guest bursts, join costs, queue age and audio underruns. Compare completed actions, hashes and events. Report highest passing and first observed failing loads separately. |

Predeclare build, content, trace, warmup, sample window, hardware and limits. Use unrounded comparisons and nonempty traces. Count on-time intervals with `100 × on_time >= 99 × total`. Record frame identity, local monotonic clocks, CPU, GPU, presentation, display refresh, repeated frames, synchronization, input latency, miss clusters, median, p95, p99, p99.9 and worst stalls. Keep upscaling, frame generation and automatic quality reduction out of native measurements.

Reconcile scheduled and completed ticks against monotonic elapsed time and
tick debt at both ends. Trace accepted work past the sampling window to
completion. Record corrections, packet traffic, loss, latency, jitter,
rejected, deferred and dropped work. Growing backlog, fewer required actions,
a rate reduction, missing samples or a selected passing interval invalidates
the whole qualification run. Measure overload separately. Log each throttle,
cap, rate change and recovery interval. Restore 60 Hz first. Never remove a
stall from a measured run to make it pass.

**Supported load.** Declare the player count, scene, active bodies, hardware,
network conditions and budgets before the run. Require the advertised 60 Hz
simulation at that load, no growing backlog and passing functional, recovery
and durability cases. Report the server's actual headroom. Keep the full
PERF-01 yard and PERF-02 headroom target separate. A miss there narrows the
claim. It cannot excuse a failure at the advertised load.

## Release and compatibility

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| REL-01 | 5 | Native OS, CPU, memory, GPU, driver and display checks around proposed minimums. Verify signed provenance, notices and exact installed files. Use matched prebuilt templates for cross-export and run on the target OS. Compare changed chunks, transfer and installed bytes for one texture. Test clean and upgraded packages, disk exhaustion, interrupted transfer, corrupt cache, stale versions, repair and rollback. After S3–S5, repeat packaged OPS-03 and PLAY-05 including rollback. Test the three desktop products on Windows and Linux at launch, then Apple silicon macOS for its follow-up. Headless servers require no display, GPU or speech hardware. |
| REL-02 | 5 | Side-by-side editor, SDK and target templates. Offline use, explicit project upgrade, impacted projects before removal, correlated traces, clean teardown and redacted diagnostics with exact symbols. Repeat the [UI-01 first session and recovery journey](editor.md#accessible-first-session). Verify onboarding, examples, local help, search, redirects, release notes and displayed versions against the packaged API. Follow server and recovery guides from a clean installation. |
| COMPAT-01 | 2–4 | Start with the first versioned fixtures, retain the first genuine prior-minor consumer as soon as available and repeat on release artifacts. Keep previous-minor packages, populated saves, schema migrations, expected outputs, rollback and a decision for every gap. Rename a field while retaining its ID. Round-trip unknown optional data and reject unknown required fields before activation. |
| LAUNCH-01 | 5 | Require every applicable mandatory check to pass on matched final artifacts. A missing, failed, blocked, skipped or stale mandatory result blocks full launch. Record [separate performance verdicts](#release-decisions), supported limits, exceptions and platform follow-ups. No test authorizes publication. |
| V1-01 | 6 | After launch, prove supported stable ranges and migrations from the oldest promised versions. Test all advertised languages, unchanged prior guests, projects, assets, profiles and populated worlds. Verify interruption, retry, optional fields and no acknowledged loss. Require two independent consumers and a networked test for promotion, published deprecation notices and no ID reuse. |

Version transport, Wasm ABI, gameplay contracts, state schemas, shader profiles and asset formats independently. Promote an experimental operation after two independent consumers and one networked test. Never recycle IDs. Publish compatibility ranges, machine-readable differences, migration guides, deprecation periods and replacement examples. Maintain stable same-major guest compatibility after 1.0.

## Evidence rules

Record the check ID, source and pins, artifact and content identities, target, command, expected and observed behavior, trace, diagnostics, costs, owner and gaps. Separate source, build, headless, worker, live host, GPU, multiplayer and installed results. A blocked, skipped, mismatched or missing check remains open. Use short targeted development checks. Retain EGP's distinction between routine tests and extended qualification for an actual public release. A release-mode build alone triggers neither a soak nor publication.

Use the [common launcher and folder rules](../organization.md#run-history). Keep raw runtime logs, scratch and receipts disposable. Keep fixture definitions and expected outcomes in Git. A release decision needs a durable record of the relevant revision, configuration, observed outcome and gaps outside the local run cache.

## Release decisions

Use the [per-check dependencies](coverage/acceptance.md) and [named historical cases](coverage/fixtures.md) with this register. The WRECKSHOP stages and [release matrix](README.md#products-and-systems) determine when an outcome is due. A prototype can run before the dependencies for full qualification are ready. Keep the interim result narrow. No dependency on a future 128-player run should block testing two players now.

| Decision | Evidence to review together |
| --- | --- |
| Engine and SDK | N0 through N5, N0-REG, 0A, the three 0B checks and R0 through R6. Verify current pins, profiles, [Glaze qualification](core.md#platform-data), all eleven guest adapters, actual installation and retirement evidence. |
| Editor and Git | TOOL-01 through TOOL-03 and R5. Reopen a real clean project and reproduce the packaged creator and tool-free workflows. |
| Game and hosting | Core independence, first playable, all six PLAY checks, both CREATOR checks, C01–C11, COMPAT-01, all PROFILE and STORE checks, OPS-01, OPS-02, SPEECH-01 and the separate [fair-play decision](#fair-play). |
| Distribution | PLAY-01, OPS-03, all PROFILE checks and REL-01. Verify each enabled channel, private delivery and standalone play without Steam. |
| Graphics and UI | S0–S6 and UI-01. Require actual device and whole-surface results separately from source, parser, CPU race and headless checks. |
| Dedicated server | Verify 60 Hz, timing, tick backlog, accepted work and recovery at the supported load. Report PERF-01 and PERF-02 independently for the full stretch workload. |
| Ordinary client | PERF-03 native maximum-quality intervals, missed samples and measured limits. |
| Yard client | PERF-01 workload with PERF-04 observations from the matching session. No substitution of normal-play results. |
| Release integrity | REL-01, REL-02 and affected final-artifact reruns including correct upgrades, feature exclusions, source and redistribution records. |

Pass all mandatory checks for the claimed launch products, including the
[Wasm boundary](#wasm-gameplay-boundary), all four listen policies,
offline standalone play, both English speech directions, full Workshop
delivery, the editor, accessibility and applicable defensive requirements.
Keep PERF-05 separate. Require server, ordinary-client and yard-client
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
