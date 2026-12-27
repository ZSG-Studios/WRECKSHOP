# WRECKSHOP acceptance register

[Plan](README.md) · [Evidence baseline](audit.md) · [Runtime](runtime.md) · [Editor](editor.md) · [Operations](packages.md)

This register maps the **57 checks** in EGP's acceptance matrix to WRECKSHOP. The IDs preserve traceability to the [reviewed plan](audit.md#source-record). The stage numbers refer to [WRECKSHOP delivery](README.md#delivery-order). **All new runtime and release proofs are pending.** Replacement of a Godot-specific check describes a change of scope. It grants no pass.

## Core game independence

The [experience switching test](core.md#make-the-separation-testable) is specific to WRECKSHOP. In stage 0, start an empty project without installed Sandbox files. In stage 1, load movement on the same platform. In stages 2–3, install Sandbox through the public package path, replace a tool, use its underlying operation from a second experience and return to an empty project. Compare the platform executable identities, loaded dependencies, entity counts, input bindings, worker instances and outstanding jobs. Require no Sandbox-only API, residual state or implicit fallback.

## First playable decision

Stage 1 requires the [world and worker prerequisites](runtime.md#before-the-first-session) followed by a [live session](runtime.md#first-playable-session). Start with one Windows run, then repeat on Linux and across systems. For each combination capture all of the following.

- One authoritative host advances Rapier at 60 Hz. Two distinct graphical clients join the same experience through Lightyear. The Rust guest runs in the live worker.
- Either player can move the same visible body. One controller wins contention. A real contact begins once per entry. Positions, ownership and counters agree at matching confirmed ticks.
- Removing movement permission or disabling the addon stops input-driven motion. An expired nonzero generation, bad second command and interrupted worker each leave no partial effect. Other work continues. Recovery and a fresh control succeed.
- Rejoin delivers current state, with no duplicate cues. Include the test inputs, expected outcomes, actual host and client observations and all outstanding differences.

This is an early subset of N2, R4 and PLAY-02. The construction yard, full SDK, Workshop and scale workloads have their own decisions.

**Planned run layout.** Give the future multiplayer runner the subject `experiences/movement/multiplayer` and one UTC run name such as `2026-12-27_15-10-00-two-clients`. Keep `host.log`, `worker.log`, `client-a.log` and `client-b.log` loose in that run under `.data/logs/`. Mirror the subject and run under `.data/testing/` for scratch and `.data/validation/` for `result.json` and the tick comparison. Register the subject with the common run and retention helpers. Keep standalone `addons/rust/movement` results independent.

## Native and guest foundation

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| N0 | 0 | Freeze source, all five upstream pins and patches, lockfile, compiler and tool pins, generated inputs, licenses, expected results and clean comparison builds. Record native evidence separately by OS. |
| N0-REG | 0 | Replace EGP's registry repair with WRECKSHOP test discovery. Enumerate workspace, worker, addon and experience checks. A missing fixture fails. Changed inputs invalidate dependent evidence. |
| R0 | 0 | Inventory actual consumers, startup, fixture ownership and exports. Transfer the old identity, impairment and rejoin scenarios. Leave EGP's 48 fixtures, 35 associated files and 45 validation entries in that project. |
| 0A | 0 | Headless parent, cycle, detach, slot reuse, stale handle and fresh-epoch restore. Match logical state and event order across worker counts and verify clean shutdown. |
| N1 | 0–3 | Start native apps without a host CLR. Test absence of an optional compiler. Only building that guest language should require it. |
| R1 | 0–3 | One owner per service. Check startup, shutdown, missing dependencies, private worker boundaries, and later real import and export. |
| 0B-REF | 0–3 | Compare ABI v2 bytes, all eight grant masks, bounds, denied and stale cases, healthy peers and state. Start scalar. Compare grouped widths 1, 4 and 16 when implemented, including an invalid final record. |
| N2 | 1–3 | Live Rust proof first. Then independently built C++, managed C# and Luau read the same object and commit the same authorized change once. Repeat for remaining languages. Include failure, memory, diagnostics, IPC and clean toolchain-free play. |
| 0B-LAB | 3 | Build one matched eleven-language scenario with headless, interactive and GPU observations. Compare contacts, reset, skipped owners, four views, cold and cached paths, one and sixteen active stores, parking and wake. EGP's seven- and eight-owner numbers stay historical. |
| 0B-CS | 3 | Prove real .NET 11 or newer guest execution, GC, class libraries, project references, generic and virtual calls, collections and private state. Check reflection, exceptions, async and serialization separately. Compare incremental active private commit against EGP's 2 MiB trial target. Measure file size and first-use cost separately. |
| R2 | 2–4 | Qualify needed noise, data conversion and Opus behavior on representative packages. Test cold and warm paths and one registration per profile. Prior FastNoise2 and Glaze choices need independent justification. |
| R3 | 2–3 | Round-trip Blender imports, nested prefabs, scene overrides, cook, export, editing, stable IDs, cells, saves and recovery. Explain broken references and unsupported legacy projects. |
| N3 | 2–4 | Rebuild relevant original physics, scene, save and network regressions on WRECKSHOP. Compare canonical events and authoritative replay. Carry forward behavior without a Godot compatibility loader. |
| R4 | 1–4 | Prove actual Lightyear/Replicon sessions, input, loss, jitter, visibility, correction, replay, late join, resync and reconnect. Record capacity separately. |
| N4 | 5 | Test installed applications and prebuilt guest play on clean target machines. Inspect runtime dependencies, child processes and installed files. No developer SDK or host .NET prerequisite. |
| R5 | 3–5 | Installed templates, generators, SDK, imports, exports, help, examples and notices match the supported release. Retest clean and upgraded installations. |
| N5 | 5 | EGP's managed-host deletion is inapplicable. Verify shipped WRECKSHOP artifacts exclude native gameplay loaders, editor tool loading and host CLR while retaining the managed guest SDK. |
| R6 | 5 | For each actual removal, record consumers, replacement, behavioral differences, affected tests, installed contents, rollback and attribution. Recheck startup and upgrades on final artifacts. |

## Gameplay, editor and services

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| PLAY-01 | 2 | Offline tiny game and separate tool install with Steam absent. Resolve local dependencies, stage an update and restart. Shuffle folders. Reject changed bytes, cycles, missing requirements, contradictory bounds and reversed dependencies. |
| PLAY-02 | 2 | After movement, build and reopen the shared gate. Test construction, owner-specific undo, late join and independent blank mode in preview, dedicated and packaged play. Record separate scale evidence when available. |
| PLAY-03 | 3 | The same sensor works in Sandbox, a vehicle course and a puzzle room. Remove the alarm, change providers and reuse race logic in two games. Check closed mode, library pins, content-only packs, duplicate assemblies, seats, revoked control, conflicting edits and AI cancellation. |
| PLAY-04 | 4 | Compare two modifier orders, then all six with three languages. Repeat a rejected operation 1,000 times without affecting a peer. Exercise duplicate requests, memory pressure, denied timer removal, revoked timers, missing packages, failed migration and recovery. Compare live and saved state independently. |
| PLAY-05 | 4 | Empty-cache join, interrupted download, new revision during transfer, fresh process identities, save restoration and same-server rejoin. Cancel during download and server startup separately. Prove hot reload stays in preview. |
| PLAY-06 | 5 | A clean SDK authors a map and configurable addon. A second player syncs, changes the setting and plays without editor tools. Repeat with tools present and compare exported behavior. |
| CREATOR-01 | 3–5 | Generate reference, guides and working examples for the eleven exercises below. Test each available language on supported targets and report gaps explicitly. |
| CREATOR-02 | 3–5 | Verify positive, denied, stale and duplicate cases in preview and actual packaged sessions. Include typed connections built without new code, cancellation and cycle limits. |
| TOOL-01 | 3–5 | Editor and CLI agree on manifests. Create a blank mode and tool, inspect a refusal, run two clients, diagnose a correction, profile a frame, pack a map and service, install in a second profile and verify a failed fixture. |
| TOOL-02 | 3–5 | Use the packaged editor SDK for a native panel, command and inspector. Test approval, incompatible update, inert clone, disable, safe mode, undo and tool-free export. Compare public gameplay API and import identities. |
| TOOL-03 | 3–5 | Merge independent prefab edits between workstations. Resolve a conflicting field, deletion and binary change explicitly. Recover from dirty switching, lost remote and accidental discard. Verify renamed references. |
| UI-01 | 3–5 | Adapt the single-framework requirement to Bevy game widgets and moving panels plus the full GPUI editor. Exercise inventory, docking, localization, IME, scaling, narration, focus, protected controls and accessible operation. Include the [viewport proof](editor.md#first-viewport). |
| STORE-01 | 2 | Offline durability, single writer, forced shutdown, full disk, stale revisions, lost reply, migration and clean backup restore. Compare like-for-like local storage candidates. |
| STORE-02 | 2–5 | Save during active construction, checkpoint and concurrent transfers. Reconcile all acknowledged operations. Measure queue bounds, commit tails, memory, disk and restore cost. Record the crowded yard trial separately. |
| STORE-03 | 4 | Hosted ownership change, concurrent records, version mismatch, service loss, rollback, retry and backup restoration under predeclared budgets. Keep local and hosted comparisons separate. |
| SPEECH-01 | 4–5 | Offline English recognition and synthesis, spoken tool selection, captions and cancellation. Measure accuracy and latency during play. Verify consent withdrawal, mute, model rights, missing model, interrupted install and server independence. |

### Creator exercises

Each example ships an initial scene, expected state and events, required grants and a refused variation. Run as both a game and separate addon where the contract allows.

| Exercise | Positive outcome | Failure or edge case |
| --- | --- | --- |
| C01 | Contact damage once on entry and after re-entry | Resting contact, duplicates or missing contract cause no extra damage. |
| C02 | Health clamps, independent armor and one death across all six orders | Invalid values, unauthorized writes and replay cannot add a death. |
| C03 | Move and jump on a moving platform and reconcile | A jump event cannot read arbitrary input or change another motor. |
| C04 | Respawn after five simulated seconds. Save after two, restore and wait three | Reject stale, revoked and duplicate timers. Preserve player identity. |
| C05 | Two players contest an item and one receives it | Retry after a lost reply. A failed inventory credit leaves the item intact. |
| C06 | Door prompt follows keyboard and controller rebinding and closes later | Recheck obstruction, ownership and generation. A modal consumes the action. |
| C07 | Fire an attached weapon with a predicted cue and one server decision | Denied shots cause no extra effect. History stays server-side. |
| C08 | Owned enemy uses navigation, sensing and a behavior task | Losing sight, rights or path cancels exactly once. Target health needs separate access. |
| C09 | Keep five wolves across active, reserved and dormant residents | Cell return, racing spawners or denied prefabs cannot double the population. |
| C10 | Show authorized replicated health after save, restore and late join | No duplicate subscription, foreign private view or HUD-initiated world restore. |
| C11 | Replicate and persist an addon field, disable and restore it | Cache clearing, profile import and settings changes preserve durable ownership. |

## Distribution and operations

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| OPS-01 | 4 | Offline, LAN, direct, listen and dedicated paths. Cover guest and verified identities, stale listings, invites, chat, moderation, administration, reports, privacy, optional local suspension and restoration. Remove providers independently. |
| OPS-02 | 4 | Test [all four listen policies](packages.md#hosting-and-community) during grabs, welds, inventory transfers and saves. Check loss, partition, missing consent, no successor and returning owner. Require one history with no lost acknowledged operations. |
| OPS-03 | 3–5 | After local delivery, prove Workshop publication, update, in-game subscription, activation and both collection flows. Cover missing pins, opt-in recommendations, provider outages, interrupted submissions, private delivery, standalone play and permitted reuse. |
| PROFILE-01 | 2 | Manual and shared dependencies survive disable. Test unused-package preview, cancel, late reuse, reinstall and settings. Reverse competing providers and verify one winner and unchanged unrelated features. |
| PROFILE-02 | 3 | Test cache scopes and outstanding readers. Follow, fork, cancel, compare, select changes and undo. A failed merge cannot alter either profile. Check 20 revisions plus last success. |
| PROFILE-03 | 3–4 | Verify defaults, overrides and exact import before automatic changes. Change policy after staging. Restart twice. Test assigned server profile, failed activation, operator reassignment and matching rollback. |

## Graphics

| EGP ID | Stage | WRECKSHOP proof |
| --- | --- | --- |
| S0 | 0–2 | Inventory actual Bevy pipelines, generated variants, devices and native reference captures. Record defaults, templates and editor paths. |
| S1 | 2–3 | Validate the pinned WESL source path, layouts, resources and device limits. Reject missing imports, cycles, incompatible stages, excessive variants and failed processing. |
| S2 | 2–4 | Compare geometry, lighting, shadows, skinning, UI, sky, fog, particles, post effects and compute. Check motion, depth, HDR, transparency, synchronization and full dimensions. |
| S3 | 3–4 | Verify material previews, tools, gizmos, editor viewport, game UI and moving panels. Compare cold and incremental cooking, exports and source-linked errors. |
| S4 | 3–4 | Test shader-only and combined packages independently of Wasm startup. Check typed handles, bounded dispatch, readback, cancellation, ownership, conflicting writes, protected overlays and total budgets. |
| S5 | 5 | Compare each retained variant using predeclared tolerances, device and driver identity. Exercise cold, warm and restart caches, stale in-flight writes, Linux races, resize, lost device and recovery. |
| S6 | 5 | Replace Godot compiler retirement with a shipped-path audit. Verify the supported WESL path, no undeclared publisher binaries, no editor-only paths in gameplay and native-size output. Rerun final visual and performance checks. |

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
| REL-01 | 5 | Native OS, CPU, memory, GPU, driver and display checks around proposed minimums. Verify signed provenance, redistribution and notices, clean and upgraded packages, one-texture delta, disk exhaustion, repair and rollback. Headless servers require no display, GPU or speech hardware. |
| REL-02 | 5 | Side-by-side editor, SDK and target templates. Offline use, explicit project upgrade, impacted projects before removal, correlated traces, clean teardown and redacted diagnostics with exact symbols. Match guides to packaged API. |
| COMPAT-01 | 2–5 | Keep previous-minor packages, populated saves, schema migrations, expected outputs, rollback and an explicit disposition for each version gap. |
| LAUNCH-01 | 5 | Review all preceding groups on final artifacts. Separate engine/SDK, editor/Git, game/operations, distribution, graphics/UI, release integrity and three performance verdicts. Disclose actual scale limits and outstanding results. No test authorizes publication. |
| V1-01 | 6 | After launch, prove supported stable ranges and migrations from the oldest promised versions. Test all advertised languages, unchanged prior guests, projects, assets, profiles and populated worlds. Verify interruption, retry, unknown optional fields and no acknowledged loss. |

Version transport, Wasm ABI, gameplay contracts, state schemas, shader profiles and asset formats independently. Promote an experimental operation after two independent consumers and one networked test. Never recycle IDs. Publish compatibility ranges, machine-readable differences, migration guides, deprecation periods and replacement examples. Maintain stable same-major guest compatibility after 1.0.

## Evidence rules

Record the check ID, source and pins, artifact and content identities, target, command, expected and observed behavior, trace, diagnostics, costs, owner and gaps. Separate source, build, headless, worker, live host, GPU, multiplayer and installed results. A blocked, skipped, mismatched or missing check remains open. Use short targeted development checks. Retain EGP's distinction between routine tests and extended qualification for an actual public release. A release-mode build alone triggers neither a soak nor publication.

Use the [common launcher and folder rules](../organization.md#run-history). Keep raw runtime logs, scratch and receipts disposable. Keep fixture definitions and expected outcomes in Git. A release decision needs a durable record of the relevant revision, configuration, observed outcome and gaps outside the local run cache.
