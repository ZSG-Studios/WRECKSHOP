# WRECKSHOP acceptance register

[Plan](README.md) · [Evidence baseline](audit.md) · [Runtime](runtime.md) · [Editor](editor.md) · [Operations](packages.md)

This register maps the **57 checks** in EGP's acceptance matrix to WRECKSHOP. The [acceptance source map](coverage/acceptance.md) gives prerequisites and negative cases for each ID. Use it with the [fixture index](coverage/fixtures.md). Cases in both are part of their linked checks. The stage numbers refer to [WRECKSHOP delivery](README.md#delivery-order). **All new runtime and release proofs are pending.** Replacement of a Godot-specific check describes a change of scope. It grants no pass.

## Core game independence

The [experience switching test](core.md#make-the-separation-testable) is specific to WRECKSHOP. In stage 0, start an empty project without installed Sandbox files. In stage 1, load movement on the same platform. In stages 2–3, install Sandbox through the public package path, replace a tool, use its underlying operation from a second experience and return to an empty project. Compare the platform executable identities, loaded dependencies, entity counts, input bindings, worker instances and outstanding jobs. Require no Sandbox-only API, residual state or implicit fallback.

## Wasm gameplay boundary

Verify the [gameplay boundary](core.md#wasm-gameplay-boundary) and [module ownership](bindings.md#module-ownership) with the same platform source and resolved feature set in editor play, a packaged client and a dedicated server. Record executable and package identities, realm, ABI version, loaded dependencies, service registrations and observed effects. Retain the existing movement v2 bytes and behavior as a regression control.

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

Use one row per OS, device, package, language, execution realm and operation. Match immutable release and guest identities. Record target-specific host and cooked asset variants separately. Repeat the empty project, Rust object, cross-language gate, creator exercises, WESL families, UI, audio, saves and mixed desktop play with servers on all three desktop systems. Include suspend and resume, touch capture, memory pressure, interrupted downloads, permission loss, crash and reconnect. Keep failed and unsupported rows visible. Missing required functionality blocks that platform. No date is set. Mobile editor and dedicated server products remain uncommitted.

## Fair play

Record a separate verdict for server authority, WRECKSHOP-owned anti-cheat and moderation review. Include every supported desktop and mobile client, a mixed session, a headless server on each desktop OS, listen hosting, offline, LAN and direct play without Steam or external detection services. Test legitimate package replacements, permitted overrides and accessibility inputs. Confirm ordinary correction and guest faults stay distinguishable from confirmed findings. Require equivalent protections, appropriate review, privacy and redress. Daybreak owns sensitive qualification. Leave an unverified path pending.

## Native and guest foundation

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| N0 | 0 | Freeze source, all six upstream pins and patches, lockfile, compiler and tool pins, generated inputs, licenses, expected results and clean comparison builds. Record native evidence separately by OS. |
| N0-REG | 0 | Replace EGP's registry repair with WRECKSHOP test discovery. Enumerate workspace, worker, addon and experience checks. A missing fixture fails. Changed inputs invalidate dependent evidence. |
| R0 | 0 | Inventory actual consumers, startup, fixture ownership and exports. Transfer the old identity, impairment and rejoin scenarios. Use the [individual dispositions](coverage/fixtures.md) for 48 fixtures, 35 supporting inputs and 45 validation IDs. Preserve the archive separately. |
| 0A | 0 | Headless parent, cycle, detach, slot reuse, stale handle and fresh-epoch restore. Match logical state and event order across worker counts and verify clean shutdown. |
| N1 | 0–3 | Start native apps without a host CLR. Test absence of an optional compiler. Only building that guest language should require it. |
| R1 | 0–3 | One owner per service. Check startup, shutdown, missing dependencies, private worker boundaries, and later real import and export. |
| 0B-REF | 0–3 | Compare ABI v2 bytes, all eight grant masks, bounds, denied and stale cases, healthy peers and state. Start scalar. Compare grouped widths 1, 4 and 16 when implemented, including an invalid final record. |
| N2 | 1–3 | Live Rust proof first. Then independently built C++, managed C# and Luau read the same object and commit the same authorized change once. Repeat for remaining languages. Include failure, memory, diagnostics, IPC and clean toolchain-free play. |
| 0B-LAB | 3 | Build one matched eleven-language scenario with headless, interactive and GPU observations. Compare contacts, reset, skipped owners, four views, cold and cached paths, one and sixteen active stores, parking and wake. EGP's seven- and eight-owner numbers stay historical. |
| 0B-CS | 3 | Prove real .NET 11 or newer guest execution, GC, class libraries, project references, generic and virtual calls, collections and private state. Check reflection, exceptions, async and serialization separately. Compare incremental active private commit against EGP's 2 MiB trial target. Measure file size and first-use cost separately. |
| R2 | 2–4 | Qualify [Glaze for platform data](core.md#platform-data) using real documents, [queries, patches and binary conversions](libraries.md#glaze-and-world-data), malformed inputs and matched cold and warm cost. Verify migration and rollback before replacing current readers. Qualify [FastNoise2 and FastSIMD](core.md#terrain-and-procedural-textures) for terrain grids and procedural textures with seed, graph, CPU-path and seam checks. Run the [Landmass and Rerecast cases](runtime.md#character-navigation) headlessly. Verify the pinned Bevy graph, separate 2D meshes, 3D Rapier geometry, links, streaming, avoidance and actual displacement. Test Opus separately. Verify one owner per service, standalone operation and clean export. |
| R3 | 2–3 | Round-trip Blender imports, nested prefabs, scene overrides, cook, export, editing, stable IDs, cells, saves and recovery. Explain broken references and unsupported legacy projects. |
| N3 | 2–4 | Rebuild relevant original physics, scene, save and network regressions on WRECKSHOP. Compare canonical events and authoritative replay. Restore a rotating support and a sleeping stack. Compare subsequent contact response with an uninterrupted control. Carry forward behavior without a Godot compatibility loader. |
| R4 | 1–4 | Prove actual Lightyear/Replicon sessions, input, loss, jitter, visibility, correction, replay, late join, resync and reconnect. Correct and restore both 2D and 3D state. Exercise missing prediction dependencies and early confirmation. Preserve Signal Recovery saturation refusal separately. Its historical 249 bots, one human and 32,768 entities do not qualify WAN or yard capacity. |
| N4 | 5 | Test installed applications and prebuilt guest play on clean target machines. Inspect runtime dependencies, child processes and installed files. No developer SDK or host .NET prerequisite. |
| R5 | 3–5 | Installed templates, generators, SDK, imports, exports, help, examples and notices match the supported release. Retest clean and upgraded installations. |
| N5 | 5 | EGP's managed-host deletion is inapplicable. Verify that the native Rust platform loader is the sole gameplay integration with Bevy and its libraries. Game, launcher, server, worker and gameplay exports contain no package-provided native gameplay modules, native editor tool loading or host CLR. Retain the managed guest SDK. |
| R6 | 5 | For each actual removal, record consumers, replacement, behavioral differences, affected tests, installed contents, rollback and attribution. Recheck startup and upgrades on final artifacts. |

## Gameplay, editor and services

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| PLAY-01 | 2 | Offline tiny game and separate tool install with Steam absent. Resolve local dependencies, stage an update and restart. Shuffle folders. Reject changed bytes, cycles, missing requirements, contradictory bounds and reversed dependencies. |
| PLAY-02 | 2 | After movement, build and reopen the shared gate. Test construction, owner-specific undo, late join and independent blank mode in preview, dedicated and packaged play. Record separate scale evidence when available. |
| PLAY-03 | 3 | Use one unchanged sensor in three independent experiences with no sensor-specific game code. Removing the alarm leaves the gate and sensor operational. Run the identical race mode and checkpoints in Sandbox and the vehicle course. Test closed-experience refusal, independent library pins, data-only packs, duplicate assemblies, seat exit, disconnect and takeover, conflicting edits and AI cancellation. |
| PLAY-04 | 4 | Compare two modifier orders, then all six with three languages. Repeat a rejected operation 1,000 times without affecting a peer. Exercise duplicate requests, memory pressure, denied timer removal, revoked timers, missing packages, failed migration and recovery. Compare live and saved state independently. |
| PLAY-05 | 4 | Empty-cache join, interrupted download, new revision during transfer, fresh process identities, save restoration and same-server rejoin. Cancel during download and server startup separately. Prove hot reload stays in preview. |
| PLAY-06 | 5 | A clean SDK authors a map and configurable addon. A second player syncs, changes the setting and plays without editor tools. Repeat with tools present and compare exported behavior. |
| CREATOR-01 | 3–5 | Generate reference, guides and working examples for the eleven exercises below. Test each available language on supported targets and report gaps explicitly. |
| CREATOR-02 | 3–5 | Verify positive, denied, stale and duplicate cases in preview and actual packaged sessions. Include typed connections built without new code, cancellation and cycle limits. |
| TOOL-01 | 3–5 | Editor and CLI agree on manifests. Create a blank mode and tool, inspect a refusal, run two clients, diagnose a correction, profile a frame, pack a map and service, install in a second profile and verify a failed fixture. Compile the documented examples against the packaged SDK in all eleven languages. |
| TOOL-02 | 3–5 | Run [Create → Install → Enable → Disable](editor.md#creator-workflows) for a native C++ authoring tool, command, panel and inspector in the standalone editor on two workstations. Verify inert discovery, approval, incompatible update, safe mode and undo. Compare tool-free preview, export, client, standalone, listen and dedicated results, public gameplay APIs and imports. Editor play uses the same Wasm gameplay path as packaged play. |
| TOOL-03 | 3–5 | Merge nested prefab edits by stable ID on Windows and Linux. Preserve order. Resolve a conflicting field, deletion, ambiguous move and binary change explicitly. Recover from dirty switching, lost remote and accidental discard. Verify renamed references. |
| UI-01 | 3–5 | Require an actual platform result per [editor surface](editor.md#creator-workflows), including secondary windows and errors. Test a scrolling inventory, a moving Bevy world panel and a multi-display GPUI Inspector separately. Verify live accessibility tree names, states and focus with narration enabled, localization, IME, scaling, protected controls and the [viewport](editor.md#first-viewport). |
| STORE-01 | 2 | Prove [embedded DuckDB](packages.md#one-database-engine) offline across worlds, profiles, inventory, launcher and asset indexes. Verify single-world ownership, forced shutdown, full disk, stale revisions, lost reply, migration and clean backup restore. Interrupt publication during a cross-cell move. Restore exactly one object with its original stable ID and valid references. Repeat on each supported target. Use the same trace for the SQLite reference only. |
| STORE-02 | 2–5 | Checkpoint DuckDB during construction and concurrent transfers. Interrupt between commit and response. Verify debit, credit and retry receipt together. Require zero duplicate or lost acknowledged operations at a declared concurrent load. Measure queue bounds, commit tails, memory, disk and restore cost. Repeat the separate 128-builder stretch trial when the workload is available. |
| STORE-03 | 4 | Use DuckDB through the owning Rust service. Exercise genuine concurrent hosted transactions, directory, issue and compatibility records, dashboards, profiling, analytics and reporting. Verify contention, failover, upgrade, outage, retry and restore under predeclared budgets. Exercise disjoint and competing writes in the owner process, lost replies and ownership transfer. Compare a fixed hosted trace with PostgreSQL and a pinned Quack trial separately. Neither is a second backend. |
| SPEECH-01 | 4–5 | Verify [sherpa-onnx](packages.md#offline-speech) for both offline English recognition and synthesis, spoken tool selection, captions and cancellation. Keep model, runtime and pack decisions separate. Measure accuracy and latency during play. Verify consent withdrawal, mute, model rights, missing model, interrupted install and server independence. |

### Creator exercises

Each example ships an initial scene, expected state and events, required grants and a refused variation. Run as both a game and separate addon where the contract allows.

| Exercise | Positive outcome | Failure or edge case |
| --- | --- | --- |
| C01 | Change damage power in the Inspector. Apply one hit on entry and after re-entry | Resting contact, duplicates or missing contract cause no extra damage. |
| C02 | Health clamps, independent armor and one death across all six orders | Invalid values, unauthorized writes and replay cannot add a death. |
| C03 | Move and jump on a moving platform and reconcile | A jump event cannot read arbitrary input or change another motor. |
| C04 | Respawn after five simulated seconds. Save after two, restore and wait three | Reject stale, revoked and duplicate timers. Preserve player identity. |
| C05 | Two players contest an item and one receives it | Retry after a lost reply. A failed inventory credit leaves the item intact. |
| C06 | Door prompt follows keyboard and controller rebinding and closes later | Recheck obstruction, ownership and generation. A modal consumes the action. |
| C07 | Fire an attached weapon with a predicted cue and one server decision | Denied shots cause no extra effect. History stays server-side. |
| C08 | An owned enemy uses [Landmass routes and avoidance](runtime.md#character-navigation), sensing and a behavior task. Check 2D and multi-level 3D separately. | Check overlapping floors, moving blockers and Rapier feedback. Losing sight, rights or path cancels exactly once. Target health needs separate access. |
| C09 | Keep five wolves across active, reserved and dormant residents | Cell return, racing spawners or denied prefabs cannot double the population. |
| C10 | Show authorized replicated health after save, restore and late join | No duplicate subscription, foreign private view or HUD-initiated world restore. |
| C11 | Show a persisted addon field in a panel only to its permitted audience. Disable and restore the addon and its field | Cache clearing, profile import and settings changes preserve durable ownership. |

## Distribution and operations

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| OPS-01 | 4 | Offline, LAN, direct, listen and dedicated paths. Cover guest and verified identities, stale listings, invites, chat, moderation, administration, reports, privacy, optional local suspension and restoration. Remove providers independently. |
| OPS-02 | 4 | Test [all four listen policies](packages.md#hosting-and-community) during grabs, welds, inventory transfers and saves. Check loss, partition, missing consent, no successor and returning owner. Lose the active host immediately after a protected acknowledgment. Recover exactly one transfer under crash-recoverable policies. Require one history with no lost acknowledged operations. |
| OPS-03 | 3–5 | After local delivery, prove Workshop publication, update, in-game subscription, activation and both collection flows. Cover missing pins, opt-in recommendations, provider outages, interrupted submissions, private delivery, standalone play and permitted reuse. |
| PROFILE-01 | 2 | Manual and shared dependencies survive disable. Test unused-package preview, cancel, late reuse, reinstall and settings. Reverse competing providers and verify one winner and unchanged unrelated features. |
| PROFILE-02 | 3 | Test cache scopes and outstanding readers. Follow, fork, cancel, compare, select changes and undo. A failed merge cannot alter either profile. Check 20 revisions plus last success. |
| PROFILE-03 | 3–4 | Verify defaults, overrides and exact import before automatic changes. Change policy after staging. Restart twice. Test assigned server profile, failed activation, operator reassignment and matching rollback. |

## Graphics

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| S0 | 0–2 | Inventory actual Bevy pipelines, generated variants, devices and native reference captures. Record defaults, templates and editor paths. |
| S1 | 2–3 | Record WESL parser diagnostics independently of pipeline or device results. Validate source closure, layouts, resources and device limits. Reject missing imports, cycles, incompatible stages, excessive variants and failed processing. |
| S2 | 2–4 | Compare geometry, lighting, shadows, skinning, UI, sky, fog, particles, post effects and compute. Check motion, depth, HDR, transparency, synchronization and full dimensions. |
| S3 | 3–4 | Verify material previews, tools, gizmos, editor viewport, game UI and moving panels. Exercise WESL editing, highlighting, completion, errors and material preview. Match offline clean and incremental CLI and editor cooks after one import changes. Reject visual shader graphs and converters. Keep unrelated editor graph tools. |
| S4 | 3–4 | Test shader-only and combined packages independently of Wasm startup. Check typed handles, bounded dispatch, readback, cancellation, ownership, conflicting writes, protected overlays and total budgets. |
| S5 | 5 | Compare each retained variant using predeclared tolerances, device and driver identity. Record CPU cache concurrency and the Linux-specific race check separately from physical GPU evidence. Test cold, warm and restart caches, stale in-flight writes, resize, lost device and recovery. |
| S6 | 5 | Replace Godot compiler retirement with a shipped-path audit. Verify the supported WESL path, no undeclared publisher binaries, no editor-only paths in gameplay and equal scene and output extents after resize. Exclude upscaling and synthesized frames in play and preview. Rerun final visual and performance checks. |

## Performance method

The following goals replace EGP's mandatory 120 FPS threshold with WRECKSHOP's **144 Hz stretch target** and treat the 128-player yard as a measured stretch goal. Keep three independent verdicts for server, normal client and crowded client. A goal is neither a frame limiter nor a supported minimum.

| EGP ID | Workload | Evidence |
| --- | --- | --- |
| PERF-01 | 128 independent sessions over real WAN, one visible yard, 25 distinct awake dynamic bodies per builder, 3,200 total, active cross-builder joints | Use eight dedicated modern CPU cores and 32 GB RAM. Run generators off the server. Verify real negotiation, inputs, edits, interest and replication. Track every body's identity each step. Replace deactivated bodies the same step. Exclude sleeping, static and kinematic filler. |
| PERF-02 | 60 Hz server with 20% p99 headroom | Elapsed critical work including required waits, excluding intentional pacing. Nearest-rank p99 at one-based rank `ceil(0.99 × N)` must be at most `0.8 × (1000/60)` ms, about 13.33 ms. |
| PERF-03 | Normal play, movement, building, interactions and UI at maximum settings | Native 2560 × 1440 on the inherited Ryzen 7 7800X3D, Radeon RX 9070 XT, 32 GB reference PC. At least 99% of consecutive fully rendered frame intervals must meet `1000/144` ms, about 6.94 ms. |
| PERF-04 | Same graphical PC participating as one of the 128, with a separate dedicated server | Use the exact PERF-03 criterion. Correlate session, authority term and workload. Record independently even when the server target is missed. |
| PERF-05 | Repeat matched work on 1, 2, 4 and 8 available cores. Compare empty, one and mixed addons, many small and few large packages | Record throughput, CPU including workers, waits, memory, I/O, streaming, checkpoints, guest bursts, join costs, queue age and audio underruns. Compare completed actions, hashes and events. Report highest passing and first observed failing loads separately. |

Predeclare build, content, trace, warmup, sample window, hardware and limits. Use unrounded comparisons and nonempty traces. Count on-time intervals with `100 × on_time >= 99 × total`. Record frame identity, local monotonic clocks, CPU, GPU, presentation, display refresh, repeated frames, synchronization, input latency, miss clusters, median, p95, p99, p99.9 and worst stalls. Keep upscaling, frame generation and automatic quality reduction out of native measurements.

Count scheduled and completed ticks, backlog at both ends, corrections, packet traffic, loss, latency, jitter, rejected, deferred and dropped work. Reconcile accepted actions through completion. Hidden slowdown, reduced work, missing samples and selective windows invalidate the trial. Test overload and recovery separately. Reduce background work first, then cap new work, disclose any last-resort tick change and restore 60 Hz first.

## Release and compatibility

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| REL-01 | 5 | Native OS, CPU, memory, GPU, driver and display checks around proposed minimums. Verify signed provenance, notices and exact installed files. Use matched prebuilt templates for cross-export and run on the target OS. Compare changed chunks, transfer and installed bytes for one texture. Test clean and upgraded packages, disk exhaustion, interrupted transfer, corrupt cache, stale versions, repair and rollback. Test the three desktop products on Windows and Linux at launch, then Apple silicon macOS for its follow-up. Headless servers require no display, GPU or speech hardware. |
| REL-02 | 5 | Side-by-side editor, SDK and target templates. Offline use, explicit project upgrade, impacted projects before removal, correlated traces, clean teardown and redacted diagnostics with exact symbols. Verify onboarding, examples, local help, search, redirects, release notes and displayed versions against the packaged API. Follow server and recovery guides from a clean installation. |
| COMPAT-01 | 2–5 | Keep previous-minor packages, populated saves, schema migrations, expected outputs, rollback and a decision for every gap. Rename a field while retaining its ID. Round-trip unknown optional data and reject unknown required fields before activation. |
| LAUNCH-01 | 5 | Review all preceding groups on final artifacts. Separate engine/SDK, editor/Git, game/operations, distribution, graphics/UI, release integrity and three performance verdicts. Disclose actual scale limits and outstanding results. No test authorizes publication. |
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
| Dedicated server | PERF-01 workload and PERF-02 tick result, including the completed load, hardware, failures and supported limits. |
| Ordinary client | PERF-03 native maximum-quality intervals, missed samples and measured limits. |
| Yard client | PERF-01 workload with PERF-04 observations from the matching session. No substitution of normal-play results. |
| Release integrity | REL-01, REL-02 and affected final-artifact reruns including correct upgrades, feature exclusions, source and redistribution records. |

Keep PERF-05 as independent scaling evidence. Review all three performance decisions even when one goal is missed or unavailable. A 128-builder yard and native 144 Hz are stretch goals. Distinguish a missed target from invalid evidence. Publish only capacities measured with the stated workload, quality and hardware. Preserve the required functional and recovery tests at the declared supported load. A lower load cannot qualify the full yard.

**Release sequence.** A labeled development build states its scope, omissions and tested limits. The same authority, privacy, integrity and isolation rules apply to features it offers. Initial public launch covers Windows and Linux client, editor and dedicated server, including actual native graphics on both OSes and the four client/server pairs. Current Windows hardware work and Linux CPU and headless checks leave Linux graphics unverified. Do not require Linux software rendering in this phase.

Repeat applicable gates for all Apple silicon Mac products, with Metal graphics and a genuinely headless server. Cover the nine desktop pairs. Android and iOS each need the [three mobile checks](#mobile-client-parity) plus six mobile-to-desktop pairs across the two clients. Track each follow-up independently without setting a date or adding it to initial launch. Only desktop products include the editor and dedicated server commitment. A platform cannot claim support based on another platform's result.

**Before a release decision.** Record the exact candidate, artifacts, expected job set, selected and executed checks, scope, accountable owner, reviewer, outcome, failures, exclusions and recovery point. Include clean and upgraded installs, native version identities, enabled features, symbols, templates and notices. Use the same first-game, cross-experience addon, Git, editor tool, offline, server and recovery examples for the manual, packaged help and website preview. Show current versions and keep old references distinct. Verify examples and search results against that release. A site preview, build or dry run confers no publishing authority.

Assign owners for host operations, support, abuse review, service cost, provider access, incident response and release recovery. Set data retention, access and cost limits before service trials. Evaluate outage, capacity, queue pressure, repair and data recovery on matching workloads. Keep diagnostics local by default. Preview and redact before explicit disclosure. Daybreak owns sensitive review. Keep manual verified platform delivery until a separate update service is qualified. Addon synchronization has its own policy.

**1.0** requires a later decision under V1-01. Retain the last eligible pre-1.0 guest binaries and the oldest promised versions of authored projects, assets, profiles, saved worlds and per-package data. Rehearse ordered migrations twice on copies. Verify denial, unknown optional data, interruption, retry, restoration and preservation of every acknowledged write. Compare public operations and observable behavior for each SDK. Issue the stable ranges, fixture versions, machine-readable changes and migration guidance together.
