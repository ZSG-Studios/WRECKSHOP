# Building a game with the creator SDK

[Platform boundary](core.md#wasm-gameplay-boundary) · [Rust owners](bindings.md#module-ownership) · [Guest ABI](abi.md) · [Release checks](acceptance.md)

This is the planned public surface. Today the [movement fixtures](../wasm.md)
exercise ABI v2 in a worker. They do not implement the operations below.

Start from an empty experience. A creator should be able to build a
cooperative salvage game where two players pilot a ferry, recover cargo,
pay out a score and resume from a checkpoint. The mode owns scoring and
round rules. A separate addon can supply a crane. Neither package needs
Sandbox, a native plugin or changes to the platform.

Use the [gameplay API guide](contracts.md) to publish a service in Wasm.
For example, a workbench can request a reservation from a crafting addon
and receive a typed reply through the same exchange a game uses. The Rust
owners below supply the underlying operations. The creator owns the service.

## Develop and inspect a project

Build against WRECKSHOP's SDK. The native Rust editor presents GPUI panels
and a Bevy viewport. All creator-written development tools run as Wasm
guests using [editor-only operations](abi.md#authoring-and-gameplay-operations).
Select and enable a tool locally for a project. Discovering its files or
opening the project leaves it inactive. Disabling it retires its commands,
panels, subscriptions and pending work while preserving authored edits and
undo history. Most advanced WRECKSHOP tools ship as optional Wasm extensions
on that same surface. Keep each tool's settings and dependencies separate.
A bundled tool can be disabled and re-enabled independently. The core opens
projects, owns documents and the basic viewport, and hands Play to the standard
loader with optional tools disabled or in safe mode.

| Task and editor owner | Guest operation and lifetime | Independent check |
| --- | --- | --- |
| Understand the project · project resolver | Read the selected experience, mode, profile IDs, effective settings and ordered addon graph by project revision. Follow an edge to the requested version, selected provider or reason it is missing. | Switch profiles with different providers. Compare the graph with the loader's resolved selection. Reject an edit based on the old revision. |
| Add a workflow · interface and input | Register a named command, shortcut and dockable panel for this activation. Describe controls and handle typed focus, action and selection events. | Invoke once from each entry point. Close the panel during a selection change and check focus returns without a late callback. |
| Edit a scene · scene and viewport | Bind an inspector to selected fields. Submit gizmo shapes and process drag events for the displayed view. Commit a revisioned edit through undo or cancel the preview. | Edit a nested prefab, undo once and reopen. A cancelled drag or stale selection produces no saved change. |
| Import content · assets | Request an import from selected asset IDs and typed options. Inspect dependencies, progress and diagnostics by job ID. Save the resulting recipe as ordinary project data. | Reimport with the tool absent. Compare asset IDs and content. Cancel an earlier job and ignore its late result. |
| Debug a run · Play | Request Play or Stop for the selected snapshot. Inspect a recorded tick by session ID. Follow a stable entity, field origin, addon, operation and request to a value, refusal or available source span. | Change an addon setting and start a new session. Verify the loaded value and trace a known refusal. A historical selection cannot change live state. |
| Profile a task · diagnostics | Request a capture and query bounded frame or tick summaries by package, role and operation. Read timings, waits, counts and dropped samples for the capture ID. | Compare one capture with the [CLI and Profiler](diagnostics.md#find-the-cause). Distinguish an unavailable measurement from a measured zero. |

Play uses the standard game loader with the chosen project's actual graph,
settings, addons and realm profiles. Compare its session record with the
requested snapshot. Report unresolved dependencies before starting. The
editor tool stays outside the session. Save ordinary project data and asset
references so the stock editor can open, edit and recook the project and Play
can run the result with the authoring tool absent. A shared project or game
package cannot require the tool that authored it. Authoring records expose
WRECKSHOP concepts without raw Bevy state, engine callbacks or a general
reflection API.

In any guest invocation, use [SDK diagnostics](diagnostics.md#what-wasm-authors-can-add)
to report a typed issue, mark a span or emit a counter with units. The host
correlates the package, operation and request. A span ends with its invocation.
Repeat with capture disabled and compare gameplay results. Qualify these
paths through [TOOL-01, TOOL-02 and PERF-05](sdk-tests.md#wasm-authoring-tools).

## Reading the map

Each row names the Rust feature that implements the operation. **Client**
means local input, presentation or a replica. **Server** includes the
authority in offline and listen play. **Both** means separate instances
using their own views. Editor play uses the same roles and contracts.
Use the [tick phases](runtime.md#one-authoritative-tick) for simulation
and the displayed frame for presentation.

Resolve availability per role at load using the [version rules](abi.md#compatibility-and-values).
An unavailable required operation blocks that composition. An optional one
returns `unavailable` and leaves unrelated operations usable. A supported
operation may return `pending` while a particular resource loads.

Read views expire with their phase. Live handles also require a matching
world, realm, owner and generation. Save durable IDs and resolve fresh
handles after restore. A request ID correlates an outcome even if the
original caller has left. Never deliver a callback to a replacement instance.

## Assemble and enter a world

| Task and Rust owner | Realm and phase | Guest input, result and lifetime | Decisive check and gate |
| --- | --- | --- | --- |
| Select a mode and addons · package loader | Both, activation | Resolve versioned slots into provider bindings for this composition. Subscribe to typed events until unsubscribe or exit. | Swap a compatible sensor without changing consumer digests. Omit an optional alarm and keep the gate working. Reject an incompatible required slot before switching. PLAY-01, PLAY-03 |
| Combine addon rules · action dispatcher | Server, decide then publish | Submit a typed action against a frozen revision. Gather declared modifiers, return one outcome and notify subscribers after commit. The decision view ends with the round of callbacks. | Apply armor and damage in all six provider orders. Replay the fatal request and count one death. C02, PLAY-04 |
| Load a scene · scene streaming | Both, prepare | Request a scene or prefab ID and pose. Receive a ticket, then a linked instance for its activation generation. | Paste twice with distinct IDs. Cancel a cell load before publication and observe zero partial instances. R3, PLAY-02 |
| Stream assets · asset service | Both, load and publish | Resolve an asset ID and role-specific variant to a readiness event and a reference held until release or unload. | Delay collision data while visuals load. Keep the crossing closed until simulation is ready. Discard a late result for a retired cell. R3, PLAY-06 |
| Read and edit entities · world service | Both read at prepare, server commits | Select declared component fields and filters. Read bounded rows and change cursors. Submit spawn, edit or remove commands with target revisions. Provisional IDs resolve on commit. | Check parent and child poses, reject a cycle atomically and invalidate a recycled slot. One reader advancing leaves another unchanged. 0A, N2 |
| Convert a document · Glaze adapter | Both, load or queued job | Pass a schema ID, bounded bytes and field selection. Receive owned typed values or a field and byte offset. | Round-trip a large integer and Unicode. Distinguish missing fields from malformed input. Retain [current TOML readers](core.md#platform-data) through migration. R2 |
| Generate terrain · terrain sampler | Both, queued before cell activation | Submit a versioned graph, seed, region and spacing. Collect a tile by request ID and cell revision. Server owns collision inputs. | Compare shared edges against the declared tolerance. Discard a completion after a region edit. R2, R3 |

## Play a round

| Task and Rust owner | Realm and phase | Guest input, result and lifetime | Decisive check and gate |
| --- | --- | --- | --- |
| Bind controls · input | Client, frame capture then collect | Bind an action per player and device. Read the current prompt and sequenced press, hold, release or cancel for that binding. | Rebind while a menu is open. Unplug during a drag. Observe one cancellation and no world action. C06, UI-01 |
| Build a HUD · Bevy UI | Client, presentation | Construct keyed widgets from guest calls or layout data. Subscribe to typed events and request focus for the mounted view. | Open and close a modal, restore focus and route one action once. Removing a captured panel cancels its drag. UI-01, C10 |
| Aim and pick · camera | Client, displayed frame | Supply a camera pose, priority and viewport. Use the returned frame ID and pointer to obtain a ray or an expired-frame result. | After a cut or resize, pick against the displayed pose. Reject a retired frame. PLAY-02, UI-01 |
| Move and build · Rapier physics | Both query at prepare, server commits before simulation | Batch 2D or 3D casts against the [post-Collect view](runtime.md#time-and-collision-checks). Match sample tick and collision revision or return `unavailable`. Request body motion or joint edits by handle. Read [sampled hinge angles](abi.md#reading-a-hinge-angle) and contact events. | Return one ordered result per cast, including misses. Reject a stale joint. Count one hit per entry and one step per active space. N3, C01, C03 |
| Route an agent · navigation | Server, collect and decide | Submit position, goal, agent radius and surface revision. Landmass returns route status and steering for the current goal. Feed actual displacement back after physics. | Test a 2D maze and stacked 3D floors. Remove the target mid-query. Require one exit and no late steering. R2, C08 |
| Manage spawns · world service | Server, decide then commit | Query active, reserved and dormant residents. Submit a conditional prefab spawn against the population revision. Release the reservation on failure. The mode chooses the quota. | Race two spawners for slot five. Reload a cell and reject one prefab. Never exceed five residents or retain a failed reservation. C09 |
| Exchange multiplayer state · Lightyear integration | Client sends intent, server collects and publishes | Declare message and replicated field schemas. Submit sequenced input with a stable action key. Read confirmed revisions, corrections and session events for the current connection. | Race two players with equal sequences. [Reverse arrival and completion](runtime.md#public-gameplay-contracts) without changing the winner. Rejoin during a pickup. Receive one current baseline, no replayed pickup cue and no effect from old input. R4, C05 |
| Track a round · simulation clock | Both read at prepare, server schedules | Read tick, effective interval and simulated duration. Schedule or cancel a versioned event by scoped timer ID and target. Persist due time with the world. | Save two seconds into a five-second respawn. Pause, restore and fire once after three more simulated seconds, including across [rate changes](runtime.md#time-and-collision-checks). C04, PLAY-04 |

## Present results and leave

| Task and Rust owner | Realm and phase | Guest input, result and lifetime | Decisive check and gate |
| --- | --- | --- | --- |
| Animate a character · animation | Client, presentation | Select clip, blend and attachment IDs. Observe markers for the playback instance. Server ticks decide hits. | Interrupt a blend and skip a frame. No duplicate cue or extra hit. C07, N3 |
| Change a material · renderer | Graphical client, frame preparation | Select a [WESL asset](editor.md#shader-assets), variant and typed parameters. Receive readiness or a diagnostic for the current device generation. | Compare the visible result with a reference after resize. Reject a missing required variant. S1–S4 |
| Request compute · renderer | Graphical client, asynchronous | Submit a declared pass, bounded dimensions and inputs. Collect a small typed result or cancellation by ticket. Use it for presentation only. | Compare a known output and recreate the device mid-request. No stale delivery or change to score. S4, S5 |
| Play cues · audio | Client, presentation | Submit a cue ID, event ID, emitter and bus. Adjust or stop a playback handle until completion or unload. | Replay a correction and hear one cue. Unload the emitter and count zero live voices for it. C07, PLAY-03 |
| Use speech · speech service | Client, queued | Request recognition or synthesis for a local interaction. Receive text, playback status or cancellation for that request. | Run offline, cancel mid-request and repeat with a missing model. Report unavailable and keep manual controls usable. SPEECH-01 |
| Save and resume · DuckDB service | Server for world data, client for local settings, publish | Submit versioned records, expected revision and request ID. Reconcile a durable receipt across retries. Restore by checkpoint ID. | Conflicting live edits return [`busy`](runtime.md#guest-observations-and-delayed-work) until confirmed failure or tick application. Lose the transfer reply and repeat the request. Observe one debit and one credit. STORE-01, STORE-02 |
| Upgrade records · schema migration | Owning realm, before activation | Apply declared version steps to a copy. Return migrated records or a conflict. Keep the prior generation until publication succeeds. | Preserve unknown optional fields. Interrupt and retry without duplicating changes. Keep disabled addon data dormant. COMPAT-01, C11 |
| End a session · package loader | Both, exit | Release subscriptions, jobs, views and session handles. Report completion after draining or cancelling outstanding work. | Return to the blank mode. Count zero old callbacks, timers, captures and guest instances. Reopen with fresh handles. R1, PLAY-03 |

## Reviewing a missing operation

1. Record the creator task, smallest failing example, consumer, realm and
   expected result. Try composing existing public calls first. If the gap
   is a new gameplay rule, publish a [guest contract](contracts.md#share-a-contract)
   and stop here. Continue for missing platform capabilities.
2. Check the pinned Bevy crates, enabled Cargo features, role-specific
   registrations and selected library bindings. Record the source path,
   version, owner and actual result. A vendor symbol alone grants no SDK call.
3. Classify the gap. A reusable gameplay operation follows the
   [Rust owner and Bevy proof](bindings.md#module-ownership). An editor
   contribution belongs to its authoring owner and runs only there. A material or
   prefab belongs in assets. A cooker or Git action stays in authoring tools.
   ECS storage, GPU devices and database connections stay internal. For a
   deferred or excluded request record why, the affected task and the
   condition for reconsideration. Keep a blocked required task visible.
4. Define a new public operation once in its [feature schema](abi.md#one-definition-per-feature).
   Generate the C declarations, Rust records, eleven language bindings,
   editor completions, docs and examples together. Compare behavior with
   independently authored expectations and measure crossings, copies and
   latency before release.

## Proving a complete game

For CREATOR-01, CREATOR-02 and TOOL-01 have an independent author build
the salvage game or another original game from the installed SDK. Start
without Sandbox. Join two players, recover one item under contention,
finish the round, save, reconnect, restore the score and start again.
Run in editor play, dedicated play with packaged clients and standalone.
Reuse one unchanged addon, such as the crane, in a second independently authored game.
Compare package digests, outcomes, refusals and cleanup. Any platform edit,
private Sandbox call or replacement native gameplay code fails the exercise.

Keep this end-to-end proof alongside the [121 language and exercise pairs](acceptance.md#gameplay-editor-and-services).
Apply [binding acceptance](abi.md#binding-acceptance) and the relevant row
checks before advertising an operation on a target. Follow the existing
[qualification order](delivery.md#qualification-order) and
[release rules](acceptance.md#release-and-compatibility).
