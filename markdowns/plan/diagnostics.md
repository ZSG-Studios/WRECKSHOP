# Creator diagnostics and profiling

[Plan](README.md) · [Editor Play](editor.md#editor-modules) · [Creator API](creator-api.md) · [SDK tests](sdk-tests.md) · [Acceptance](acceptance.md)

A creator can select a slow frame or server tick, see where its time went, and reproduce the workload with profiling on or off. Use the same diagnostic records in the editor and the CLI for editor Play, standalone clients, the local headless server and installed development builds. Link each Wasm worker to its owning session. Authored scenes and disposable live worlds retain separate inspectors and histories.

## Who builds it

These are planned leads. Each handles one part of the same records.

| Part | Lead |
| --- | --- |
| Frame and tick recorder, shared collector and CLI controls, reports and exports | Tooling & Builds. Client supplies frame and input records. Server supplies tick records. |
| Versioned capture format and manifest | Shared |
| Editor **Profiler** and **Live Inspector** views | Rendering & UI |
| [Crash data and exports](#crash-data-and-exports) | Tooling & Builds, designed and reviewed by Daybreak for protection and redaction |

## Frame and tick recorder

Have the recorder ready before [LIVE-01](delivery.md#qualification-order). It needs no installed editor, window or guest profiling call. It is the first part of the collector, and later tools read the same records.

For each authority tick record the session and process identity, tick, scheduled and completed counts, local monotonic time, tick cost, tick debt and effective rate. For each rendered client frame record the frame identity, application frame interval, CPU time, input sample time, render and output dimensions and effective quality settings. Add presentation interval, GPU time, display refresh and input-to-visible response where the target can measure them. Mark the rest [unavailable](#measure-and-attribute-once). Cover the other fields in the [performance method](acceptance.md#performance-method) as their sources land.

Write into the [run folder](../organization.md#run-history) of the measured session through a bounded buffer. A slow or full disk cannot block a tick or a frame. Report every lost range. A lost range inside a sample window invalidates that window.

Client declares the proposed minimum hardware and settings profile. Before qualification, set its frame pacing, input response and stall limits from normal-play measurements under [minimum client responsiveness](acceptance.md#performance-method). Label each limit as a proposed starting point until the matched candidate is measured.

The recorder passes when an injected stall appears in both records at the right tick and frame, and completed ticks plus debt reconcile with monotonic elapsed time. A stalled writer must produce a reported gap and unchanged simulation results. A missing record is a failed or unavailable measurement, never a zero.

## Start with the pinned Bevy tools

| Facility | Available at the pin | WRECKSHOP integration |
| --- | --- | --- |
| Counters and graphs | [Bevy diagnostics](../../engine/bevy/crates/bevy_diagnostic/src/lib.rs) supply a store and frame-time, frame-count, entity-count and logging plugins. [System information](../../engine/bevy/crates/bevy_diagnostic/src/system_information_diagnostics_plugin.rs) has feature- and target-dependent CPU and memory sampling. | Register the needed plugins per app role. Distinguish application frame intervals from completed presentation intervals, server tick cost and tick debt. Add platform metrics to the same collector. |
| CPU timeline | Bevy's opt-in tracing instruments [app updates](../../engine/bevy/crates/bevy_app/src/sub_app.rs), [schedules](../../engine/bevy/crates/bevy_ecs/src/schedule/schedule.rs) and [systems](../../engine/bevy/crates/bevy_ecs/src/system/function_system.rs). [The pinned profiling guide](../../engine/bevy/docs/profiling.md) documents Chrome trace export and optional Tracy, including a higher-cost memory mode. | Add frame and fixed-tick IDs, job and request links, package ownership and explicit queue and wait stages. Make local captures usable without Tracy. Qualify any optional Tracy client and capture format against the selected build on each target. Keep its listener out of shipping profiles. |
| Graphics | The opt-in [RenderDiagnosticsPlugin](../../engine/bevy/crates/bevy_render/src/diagnostic/mod.rs) records CPU spans for instrumented work and documents GPU timestamps and pipeline statistics on Vulkan and DX12 where the relevant device features are available. It documents CPU-only timing on Metal, WebGPU and WebGL2. [The recorder](../../engine/bevy/crates/bevy_render/src/diagnostic/internal.rs) has a bounded query budget and asynchronous result delivery. | Label extraction, preparation, instrumented passes, submit and presentation separately. Qualify timestamp support and frame correlation on each eligible device. Mark headless graphics as not applicable and Metal GPU time through this path as unsupported. Keep existing graphics targets and verification order. |
| Inspect and draw | The optional [Bevy inspector](../../engine/bevy/crates/bevy_inspector/src/lib.rs) has an entity tree, component details, resources, queries, observers and diagnostic graphs. The `inspector` feature adds its F12 overlay to DefaultPlugins. [Bevy gizmos](../../engine/bevy/examples/gizmos/3d_gizmos.rs) and the [Rapier debug renderer](../../engine/rapier/bindings/bevy_rapier/src/render/mod.rs) provide graphical overlays. [Bevy asset messages](../../engine/bevy/crates/bevy_asset/src/event.rs) expose load outcomes, including dependency readiness and failure. | Reuse the pinned inspection APIs for native observations. Present typed snapshots in Bevy UI with Feathers. Add selected ECS states and transitions, stable scene IDs, input ownership, physics and navigation overlays, and asset timing by resolve, read, decode, dependency readiness and render preparation. Time asset stages explicitly. Use numeric snapshots and events in headless sessions. |

Extend Bevy's logging and tracing. Add no second logger.

These are source capabilities. The current [game features](../../game/Cargo.toml) expose opt-in remote support and dynamic linking. WRECKSHOP's linked profiler, installed tools, native timing coverage and public guest markers still need implementation and qualification. Use the existing [authoring and play boundary](editor.md#authoring-and-play-boundary) and [release rules](acceptance.md#release-and-compatibility) for native inspection and diagnostics.

## Find the cause

Keep inspector presentation in the editor target. Use the pinned Bevy
inspection tools for data where available. A capture must work without
the optional F12 overlay. Give each shortcut a single owner so opening a
panel never also activates the overlay or changes the simulation clock.
The native collector associates observations with a session and sample
tick or frame. Wasm tools receive the selected WRECKSHOP records through
[authoring operations](abi.md#authoring-and-gameplay-operations). Raw
reflection, world access and Bevy remote commands stay outside that ABI.

In the editor, open **Profiler** from Play, choose a client, server or worker, and start, pause or stop a capture. Select a spike in the frame or tick graph to open a timeline with CPU threads, schedules and systems, worker stages, physics, replication, asset work and instrumented render work. Select a span to see its own time, inclusive time, associated waits, invocation count, package release, operation and any available source location. Link to the corresponding scene selection, request outcome, resource or state snapshot. Show the reason when the source or measurement is unavailable. Allow filtering by process, realm, package, operation, severity, event, asset and time range. Make graphs navigable via keyboard and provide numeric summaries and searchable tables.

Use a separate **Live Inspector** for read-only snapshots of entities, reflected components and resources, selected states, queries, observers and recent transitions. Relate values to a known source such as an authored override, committed command or correction. Show unknown provenance when it was uncaptured. Include a read-only view of an active behavior tree or state machine with its current task, recent transitions and cancellations, fed by the [behavior state](libraries.md#navigation-terrain-and-authoring) each agent already holds. Opening, filtering or closing it cannot advance the simulation or change a task. Let Play show optional scene bounds, selection, colliders, contacts, joints and navigation paths. Route authored edits through editor transactions and show preview-only changes as disposable. Inspecting a paused or historical view must leave authoritative tick and replay behavior untouched.

Give the CLI the same start and stop controls, capture filters, summary, structured export and comparison as the editor. It must work in a local headless server session without a window, GPU or installed editor. In a graphical client it can summarize render evidence from the client collector. Return the session and export paths and explain disabled, unsupported, dropped and unavailable measurements. Command names belong to the [shared CLI](editor.md#creator-workflows). A CLI report and an editor report from one capture must agree.

| Symptom | Evidence to inspect | Next controlled comparison |
| --- | --- | --- |
| A guest rule became slow | Long exclusive guest execution for one operation. Queue time and linked host spans stay small. | Replay the same input with the prior package version and compare guest execution, call count and results. |
| A guest call appears slow because its host work is slow | A linked Rapier query, asset decode, storage commit or worker queue explains the request latency. Guest execution stays short. | Hold package and input fixed. Vary only the suspected host workload and compare queue age, native work and request tails. |
| CPU render work is short and a frame misses its deadline | Inspect available GPU pass timestamps, presentation gaps and waits independently. With no GPU timer, the GPU cause remains unknown. | Use a supported device or a separate qualified native graphics capture before attributing the stall to a GPU pass. |

## Measure and attribute once

Use a joinable session ID and process incarnation for each editor, client, server and worker. Include realm, build and package IDs, operation and request IDs, world epoch, tick or frame, phase, thread and parent or linked span. Keep local monotonic timestamps and explicit clock alignment with an error estimate where available. Use correlated requests and confirmed tick IDs across processes when clocks cannot be aligned. Never subtract unsynchronized clocks to claim cross-process latency, or associate delayed GPU readback with the frame that received it.

Report elapsed critical-path time separately from summed CPU work across threads. Distinguish inclusive and exclusive timings within a thread, including nesting and overlapping work. Link guest execution, worker queue, ABI encode/copy/decode, platform work, I/O or completion delivery and the parent request. Count each measurement once. Charge shared work to its native owner and show related packages. Apportion it only with a declared method. Use the same principle for GPU execution and shared assets. Elapsed request time includes waits and overlap. Adding it to its component spans overstates the cost.

Utilization alone proves nothing. Judge it beside completed work, correctness and input and audio deadlines. Show tails, deadline misses, queues, I/O, context switches, contention and copies by owner. Group missed frames and ticks into stutter clusters with their associated events and causes, including synchronization waits. Keep rendered frames apart from display refreshes.

- **Physics and network.** Time fixed-step phases, Rapier sync/step/writeback, scene queries and prediction separately. Count active and sleeping bodies, contacts, joints and casts by world and dimension. Record queue age, bytes by traffic class, corrections, resync, RTT where available and replication work. Keep actual input, scheduled ticks, completed ticks and delivery rates visible.
- **Assets and memory.** Correlate asset IDs with pending, failed, ready and retired events. Report process memory, live guest stores, guest linear-memory size and measured allocator statistics as distinct quantities. Show renderer allocations or estimated residency with their method. Keep shared compiled code and resources separate from incremental per-instance cost. Fuel, Wasm page limits and packaged bytes are different from execution time and live process memory.
- **Availability.** Every series has units, source, sampling window and status. Distinguish a valid measured zero from disabled, unsupported, pending, unresolved or dropped data. Keep CPU pass recording, GPU execution and display intervals distinct. Label estimates and missing sample ranges. A query budget overflow, missing symbol, lost device or full capture buffer must remain visible.

## What Wasm authors can add

Propose portable typed span begin/end and counter operations through the [creator API](creator-api.md) and generated [public binding design](abi.md). Let a guest declare a short label or schema-defined metric with units and emit it from its own invocation. The platform stamps the span and links it to the package, realm, approved operation and request. Distinguish event counts, sampled values and host-measured elapsed span time. Expose capture status separately from metric values. End or mark incomplete spans when an invocation traps, is cancelled or loses its instance. Use opaque span tokens scoped to the invocation and cap labels, frequency and record size. A disabled collector should take the cheap path with the same gameplay outcome. Keep elapsed profiling time out of simulation clocks and gameplay decisions.

ECS reflection, process and allocator sampling, renderer timestamps, packet accounting, source symbolization and cross-session trace comparison live in native tools. Guest calls add typed observations and use ordinary public game views. They expose no raw engine, profiler, process or transport handles. Keep captured source and symbols optional and follow the [crash data and export rules](#crash-data-and-exports). Daybreak owns protection and enforcement review.

Debug controls, drawing and console settings are typed, limited, scoped and
expiring. Bound debug geometry. Normal clients get no privileged form, and
released sessions disable privileged diagnostics.

## Capture and compare

Provide short on-demand captures and a bounded rolling history with explicit time, byte and sample budgets. Keep capture controls responsive when the worker or disk stalls. Report first and last sample, dropped counts and affected ranges. Preserve complete recent ranges where possible. Stop or discard diagnostic work when capacity is exhausted. Follow the [run-history layout](../organization.md#run-history). Keep authored reproduction fixtures and expected results in source control. Keep captures disposable unless the operator explicitly exports them.

Export a versioned capture plus a manifest with build and symbols identity, package lock, project or fixture revision, input trace identity, seed and effective settings, capture filters, sample window, warmup, clocks, platform, hardware, device and driver as applicable. Record unsupported and lost channels. Compare matched builds or an explicitly labeled A/B change. Keep debug and optimized development results separate, and compare equivalent optimized builds with capture off, basic metrics on and detailed tracing on. Measure any Tracy memory run separately. Keep overhead, memory and lost-sample counts beside the capture. Use matched short traces by default. Rerun the affected workloads first and report run counts, variance and unresolved tails. When comparing changes above a frame-rate target, replay the same camera, inputs and load at matching maximum quality and disclose any visual or workload difference. Performance qualification uses the [declared workload and measurement rules](acceptance.md#performance-method).

## Crash data and exports

Plan crash capture for the client, editor, launcher, server, workers and CLI. Keep every record on the machine by default. Nothing uploads automatically. Tooling & Builds leads this. Daybreak designs and reviews protection and redaction.

A record holds the role, build and symbols identity, session and process identity, package lock, failure reason, stack or minidump where the target provides one and the last bounded diagnostic history. Exclude credentials, chat, voice, transcripts, private settings, saves and creator source. Treat a minidump as private data that may still hold them.

Start with a proposed limit of five records and 256 MiB per installed product, oldest removed first. The owner can inspect and delete records at any time. A full or failing disk cannot block restart or recovery. Keep matching symbols with each release candidate, and keep private paths and source out of shipped files.

Any export or submission starts with a user action. Preview the exact files and fields, allow redaction and name the destination. Send or write only what was previewed. Cancel writes and sends nothing. Zachary operates any hosted destination ([D-04](decisions.md)). Publish one only after its access, retention and deletion are set under [privacy and personal data](packages.md#privacy-and-personal-data) ([D-05](decisions.md)). Local capture and local export work without it.

Check this under REL-02 from installed packages. Force a crash in each role. Require a local record and no network traffic. Plant a fake secret and a private path, then require a preview that matches the exported bytes and omits redacted values. Cancel once. Exceed the limit, delete a record and restart with a full disk. Symbolicate one record with the retained symbols. Mark any frame that cannot be resolved instead of guessing it.

Mark a stack frame without matching symbols as unresolved.

## Stage 1 proposed limits (proposed)

These are proposed starting points under the [performance method](acceptance.md#performance-method), not a verified hardware floor. They are committed before the first measurement, and a miss is recorded, not tuned away.

**Workload.** One headless server at 60 Hz with one Rust worker, and two graphical Windows x64 clients using Vulkan on loopback. One movable body and one sensor. The two clients move in turn, as scripted. No faults, rejoin, impairment or frame diagnostics. Wait 15 seconds after both clients have their baseline, then measure 60 seconds.

**Build.** Server and clients are the ordinary development build, the same bytes the Stage 1 freeze publishes: game code unoptimized, dependencies at `opt-level` 3, debug assertions and overflow checks on. The result belongs to that build. A miss does not show that a release build misses. The release candidate is measured at launch qualification.

**Stage 1 reference run at 144 Hz.** The server, both clients and the presentation recorder share one Windows x64 PC and one display at its current 144 Hz setting. Include their contention in the measurement. Before the run, record the exact hardware, firmware, driver, display settings and measured refresh rate privately. Omit computer names, user names, serial numbers and local paths. Label the result with the observed refresh rate. The server result applies only to this shared machine and workload. It establishes no minimum or recommended server specification. Evaluate dedicated server hardware during launch qualification.

**Server (confirmed by Server).** The window is ticks anchor+901 to anchor+4500 and 60 seconds of monotonic server time: 3600 scheduled and 3600 completed ticks, no tick debt at either end, scheduled ticks agreeing with elapsed time within one tick, no missing sample. Server critical work of a tick is its fixed-tick span plus the network receive and replication send time of its update and of any updates without a tick since the previous one; pacing sleep, First, Last, journaling and idle polling are excluded, and tick debt and the tick interval still show any delay they cause. When one update runs several ticks, each of them carries in full the receive and send time accumulated since the last update that ran a tick, through this update. A server result taken before the recorder covers receive and replication send does not count. Nearest-rank p99 at most one 60 Hz tick (16.666 ms); report separately whether it is at most 13.33 ms. This is a supported-load check at this small workload, not a PERF-02 verdict: PERF-02 needs the PERF-01 workload and 13.33 ms.

**Ordinary client.** Grade each client separately while both run together. Use the pinned default graphical client in the development build above, fixed quality and native 1280x720 render and output. The reference run measures this workload at 144 Hz. The proposed minimum profile remains Windows x64, six physical CPU cores, 16 GB RAM, a Vulkan GPU with 6 GB VRAM and the same client settings on a measured 60 Hz display. A reference result leaves both the minimum profile and the native 2560x1440 at 144 Hz stretch target unproved.

The ordinary 30 fps limit applies at either refresh rate. Count a completed presentation interval as on time if it lasts at most `1/30` second. Require at least 99% on time, using `100 × on_time >= 99 × total` without rounding. No completed interval or gap at either window edge may exceed 100 ms. The proposed physical input-to-visible limit is 150 ms at the 95th percentile. Application frame intervals, queue submissions, screenshots and requested surface modes do not establish these series. Report an unmeasurable series as unavailable, never as zero or a pass.

**Presentation conditions.** Both clients request the default VSync (FIFO) present mode; record the observed present mode and sync interval. Both windows stay visible, unoccluded and 1280x720 for the whole window. Focus does not change during the window, no other application takes it, and the record names the focused client. The unfocused client keeps the engine's default unfocused update mode.

For this reference run, use PresentMon 2.6.1 with temporary graphics events in memory. Keep only one frame file for each of the two selected clients and aggregate capture health counts from the recorder. Do not collect input or save a raw trace.

Stage 1 measures presentation intervals with a separate Windows event-tracing recorder. Without such a recorder, both client presentation series are reported as unavailable. A presented frame is selected by client process and time window, not matched to a game frame. Each client's window is the same 60 seconds as the server window, which holds ticks anchor+901 to anchor+4500. All processes are on one PC and share the Windows performance counter (QPC). The server capture header records the QPC value and frequency at its recorder origin, the window starts at that origin plus the server's window start time and lasts 60 seconds, and presented frames are selected by their QPC time in that window. Without those header values, both client presentation series are unavailable. The trace must cover both window edges: the gap from the window start to the first present and from the last present to the window end count against the 100 ms limit. An empty trace or any lost tracing event invalidates the run. Input-to-visible response is recorded as unavailable: the input is scripted and no outside observer is used. Scripted input is not physical input. The minimum client responsiveness check therefore stays open at Stage 1, and a presentation-interval pass is partial. The script drives movement only: construction, menu and camera use (S1-CL3) are not covered and stay open. A result from a faster PC is labelled as that PC's result and does not prove the minimum.

**Reporting.** For each measured series report median, p95, p99, p99.9, the worst stall and every stall of at least one second with its interval, role, tick or frame, impact and recovery.

**Crowded client.** Unavailable at Stage 1: the PERF-01 yard does not exist yet.

## Acceptance

- **LIVE-01, stage 1.** For the [first playable session](acceptance.md#first-playable-decision), run the [frame and tick recorder](#frame-and-tick-recorder) and use host-side request IDs and ticks to trace input, the server worker’s reply, the committed effect or refusal and both clients’ observations at matching confirmed ticks. Keep [movement ABI v2](runtime.md#keep-the-existing-movement-abi) unchanged. This proof needs no guest profiling calls or installed editor.
- **SDK tests and PERF-05.** Once the [diagnostic operations](#what-wasm-authors-can-add) are available, use real Wasm packages to mark a guest span and a counter in all nine languages. Induce a known slow guest, a known native delay and a queue backlog independently. Assert one operation ID across the chain, separate exclusive times and queue delay, matching authoritative results with capture off and on, and a visible incomplete span after cancellation or a trap. Flood the diagnostic buffer and stall its writer. Require bounded CPU and memory, reported loss and continued simulation. Compare overhead and tick or frame tails against predeclared limits. [SDK test evidence](sdk-tests.md#evidence-by-layer) · [Performance method](acceptance.md#performance-method)
- **TOOL-01 and REL-02.** From a clean installed SDK, capture editor Play with two clients and a local headless server. Find one slow frame and one slow tick, inspect a selected entity, a state change and a running behavior tree, and locate the same request from the editor and CLI. Repeat the relevant target steps with installed development artifacts. Export and reopen a capture offline. Verify identifiers, symbols and the same summary on both surfaces. Keep profiling optional when simply opening or running a project. [Existing creator and release gates](acceptance.md#gameplay-editor-and-services) · [Release and compatibility](acceptance.md#release-and-compatibility)
- **S5 and platform follow-ups.** Capture a known instrumented rendering workload with GPU queries available and again with them unavailable. Verify frame association through delayed results, resize or device loss. Require separate CPU and GPU evidence on the supported path and a clear availability reason elsewhere. Run hardware GPU checks on Windows in the current phase. Run Linux CPU and headless checks next. Qualify other target measurements on the existing schedule. [Graphics gates](acceptance.md#graphics) · [Platform order](README.md#products-and-systems)
