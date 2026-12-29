# Building a game with the creator SDK

[Platform boundary](core.md#wasm-gameplay-boundary) · [Rust owners](bindings.md#module-ownership) · [Guest ABI](abi.md) · [Release checks](acceptance.md)

This is the planned public surface. Today the [movement fixtures](../wasm.md)
exercise ABI v2 in a worker. The starter workflow and later APIs below
are planned.

## Start with movement

After [Stage 1 completion and explicit resume](acceptance.md#sdk-foundation),
run [SDK-FOUNDATION](sdk-tests.md#sdk-foundation) before Stage 2 feature work.
Start with the CLI and the existing Windows worker. Offer the same small
exercise in each of the nine languages. Keep the original movement fixtures
intact as references.

1. Choose a language and create a separate starter project. Open the gameplay
   file named by the CLI. Run the supplied movement example and inspect the
   direction, step count and contact count in the result.
2. In the exercise copy, complete the contact rule. Add one hit when contact
   begins. Keep the previous count on an ordinary step. Starting at four
   steps and one hit, a contact should produce five steps and two hits.
   From the same starting state, a quiet step gives five steps and one hit.
   Keep the requested direction and position unchanged and acknowledge
   only the contact tick.
3. Omit the hit increment in a disposable copy. Rebuild and run through
   Xmake. The independent check should report one hit instead of two on
   contact and point back to the editable rule. Restore the increment,
   rebuild and verify both replies outside the addon.

The creator edits gameplay in one language. SDK tooling supplies the
binding, build settings and package wiring. Players load the prepared
package through WRECKSHOP without a compiler, editor or developer SDK.
Prove that player installation separately on the packaged product. Worker
replies alone establish neither a live physics effect nor installation.

### Luau example

This is the proposed editable file. Compare it with the
[current worker fixture](../../addons/luau/movement/shared/src/addon.luau).
The binding supplies a typed tick, converts the contact flag to a boolean
and validates the named result before encoding the existing v2 reply.

```lua
return function(tick)
    return {
        movement = tick.movement,
        positionMm = tick.positionMm,
        steps = tick.steps + 1,
        hits = tick.hits + (if tick.contact then 1 else 0),
        contactAck = tick.contact,
    }
end
```

## First addon

As the broader APIs and editor arrive, start with a language picker,
a blank project and a runnable example.
Show the file to edit, the action to run it and the expected result together.
The editor and CLI create the same project. A creator who knows their chosen
language should be able to change the behavior without learning Rust, Bevy
internals, Wasm memory layout or a second language.

Teach one small change at a time. Supply the named assets and input mapping
in the starter. Let the creator see and edit the actual behavior.

| Task | What the creator writes | What to expect |
| --- | --- | --- |
| Handle input | Bind the named Interact action to a handler that changes a label. | One press changes the label once. A held key does not repeat it. |
| Play a sound | Choose a bundled sound and play it locally in that handler. | The initiating player hears it once. |
| Add a button | Give a button a label and connect its activation to the same handler. | Click or activate by keyboard. Either path works once. |
| Spawn a crate | In a server handler, request a named prefab at a position in metres. Handle the typed outcome. | Both players see one crate after acceptance. A refusal shows a reason and creates nothing. |

Use short, language-native examples. Put the ordinary call first, followed by
the expected effect, a common mistake and its fix. Offer advanced options,
batching, profiling and protocol details on separate pages. Keep the same
underlying operations and behavior as the advanced examples.

Show which side runs each handler and what permissions it needs. Generate
project wiring and build settings. Present required grants for review and
never grant extra rights to make a tutorial work. Keep the game rule in
editable source. The SDK handles encoding and dispatch. A submitted command
still needs a confirmed outcome before the UI reports success.

Follow the [usability checks](sdk-tests.md#creator-usability) in every language.

## From an addon to a game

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

Build against WRECKSHOP's SDK. The native Rust editor renders docked panels
with Bevy UI and Feathers alongside the scene viewport. A tool describes a
field, its units and the action to invoke. The editor creates the widget,
manages focus and returns a typed event tied to the active document and view.
All creator-written development tools run as Wasm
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
operation may return `pending` while a particular resource loads. Every row
uses the shared [outcome codes](abi.md#outcome-codes).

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
| Read addon settings · settings service | Both, read at prepare | Read a declared setting's effective value, source and revision. Subscribe to changes until unsubscribe or unload. A client may read permitted [player settings](packages.md#client-settings) such as locale and reduced motion. Change values through authorized configuration only. | Override a setting on the server and leave. Observe the override, then the player's own value, with one event each. A client cannot read a private server setting. PROFILE-01, PLAY-06 |
| Show translated text · localization service | Client, presentation | Pass a package string key and typed arguments. Receive text for the current locale or its [fallback](packages.md#localization). A server guest sends the key and arguments, never finished text. | Change locale with a panel open. Show a plural, a missing key and long pseudo-locale text. UI-01 |

## Play a round

| Task and Rust owner | Realm and phase | Guest input, result and lifetime | Decisive check and gate |
| --- | --- | --- | --- |
| Bind controls · input | Client, frame capture then collect | Bind an action per device for the one local player. Read the current prompt and sequenced press, hold, release or cancel for that binding. | Rebind while a menu is open. Unplug during a drag. Observe one cancellation and no world action. C06, UI-01 |
| Build a HUD · Bevy UI | Client, presentation | Construct keyed widgets from guest calls or layout data. Subscribe to typed events and request focus for the mounted view. | Open and close a modal, restore focus and route one action once. Removing a captured panel cancels its drag. UI-01, C10 |
| Aim and pick · camera | Client, displayed frame | Supply a camera pose, priority and viewport. Use the returned frame ID and pointer to obtain a ray or an expired-frame result. | After a cut or resize, pick against the displayed pose. Reject a retired frame. PLAY-02, UI-01 |
| Move and build · Rapier physics | Both query at prepare, server commits before simulation | Batch 2D or 3D casts against the [post-Collect view](runtime.md#time-and-collision-checks). Match sample tick and collision revision or return `unavailable`. Request body motion or joint edits by handle. Read [sampled hinge angles](abi.md#reading-a-hinge-angle) and contact events. | Return one ordered result per cast, including misses. Reject a stale joint. Count one hit per entry and one step per active space. N3, C01, C03 |
| Route an agent · navigation | Server, collect and decide | Submit position, goal, agent radius and surface revision. Landmass returns route status and steering for the current goal. Feed actual displacement back after physics. | Test a 2D maze and stacked 3D floors. Remove the target mid-query. Require one exit and no late steering. R2, C08 |
| Manage spawns · world service | Server, decide then commit | Query active, reserved and dormant residents. Submit a conditional prefab spawn against the population revision. Release the reservation on failure. The mode chooses the quota. | Race two spawners for slot five. Reload a cell and reject one prefab. Never exceed five residents or retain a failed reservation. C09 |
| Exchange multiplayer state · Lightyear integration | Client sends intent, server collects and publishes | Declare message and replicated field schemas. Submit sequenced input with a stable action key. Read confirmed revisions, corrections and session events for the current connection. | Race two players with equal sequences. [Reverse arrival and completion](runtime.md#public-gameplay-contracts) without changing the winner. Rejoin during a pickup. Receive one current baseline, no replayed pickup cue and no effect from old input. R4, C05 |
| Track a round · simulation clock | Both read at prepare, server schedules | Read tick, effective interval and simulated duration. Schedule or cancel a versioned event by scoped timer ID and target. Persist due time with the world. | Save two seconds into a five-second respawn. Pause, restore and fire once after three more simulated seconds, including across [rate changes](runtime.md#time-and-collision-checks). C04, PLAY-04 |
| Grab and move an object · construction service | Server, decide then commit | Request a grab by entity, expected revision and hit point. Hold a lease that ends on release, revocation, disconnect or expiry. Submit target pose, rotation, snap or freeze under that lease. The host moves the body through physics. | Race two builders for one object. Revoke during a drag, exceed range and send a late release. One holder remains and the rest change nothing. PLAY-02 |
| Build a mechanism · construction service | Server, decide then commit | Duplicate or paste a selection, weld, hinge or remove parts as one transaction group. Receive a local-to-persistent ID map on commit. Rebind external references explicitly. Copies carry no rights. | Paste twice, delete one copy and keep the other working. Include one part the actor may not edit, then exceed quota. Each refusal leaves zero partial parts. PLAY-02, PLAY-03 |
| Undo an edit · construction service | Server, decide then commit | List and undo the actor's own committed edits by edit ID and current revisions. The host builds the inverse and rechecks rights. Receive one outcome for the whole edit. | Undo a weld, then try to undo an edit another builder has since changed. The second is refused and changes nothing. Another player's history stays private. PLAY-02 |
| Read players and rights · session service | Both read at prepare, server decides | List permitted players by session-scoped player ID, with join, ready, leaving and left events. Test one named right for one player and target. Player IDs survive rejoin; connections do not. Personal account data stays out. | Rejoin during a round and keep one roster entry. Revoke a right between the read and commit. The host still refuses. A name change alters no identity. R4, OPS-01 |
| Follow the session · session service | Both, publish | Declare what the experience does when its host drops out, from the supported [host policies](packages.md#hosting-and-community). Read the active policy, readiness and authority term. Receive transfer started, completed or failed. Completed arrives only after a verified takeover. No choice or event grants authority or permits two owners. | Refuse an unsupported policy before the session opens. Transfer with a request pending. Observe one completion, fresh handles and the original request's result. A failed transfer sends no completed event. OPS-02, PLAY-05 |
| Handle a lost host · session service | Declared by the experience, server decides | Choose a [host policy](packages.md#hosting-and-community), rank eligible successors, set the wait and supply a message. The platform validates the choice and owns the authority term. | Rank an ineligible successor and see it skipped with a reason. Cut both hosts off from the coordinator. Neither writes. OPS-02 |
| Protect a mode · fair-play service | Server | Declare valid ranges and rates, mark protected actions, report a suspicious event and read permitted findings for this session. Refuse or remove a player from this session only. Follow the [fair-play rules](core.md#what-anti-cheat-covers). | Send a permitted action and one outside the declared range. Only the second is refused and reported. Attempt to read another session's findings and see it denied. FAIR-01 |
| Choose a relay · session service | Server, activation | Declare the WRECKSHOP relay, an independent provider or direct connections only. Read the path in use and its status. Guests open no socket and hold no relay credential. | Play through each provider, then stop the relay. Report it by name and leave direct play working. OPS-01 |
| Protect a mode · fair-play service | Server, decide and publish | Declare valid ranges and rates, mark protected actions and report a suspicious event. Subscribe to permitted [findings](core.md#what-anti-cheat-covers) for this session and refuse or remove a player from it. Raw client scans, device data and platform-wide sanctions stay unavailable. | Break a declared rate and observe a refusal and one report. Repeat with a permitted accessibility input and no report. Another experience's findings stay hidden. FAIR-01 |
| Assign voice channels · voice service | Server assigns, client presents | Assign players to declared team, radio or spatial channels. Read only permitted speaking and mute state. Guests receive no audio, transcript or microphone control. Player mute and block always win. | Change team with audio queued and hear nothing stale. Attempt to unmute a blocked player and observe a refusal. OPS-01 |
| Draw random values · SDK over a host stream | Both, any gameplay callback | Open a declared stream and draw typed values. Follow the [random value rules](#random-values). | Replay, save mid-sequence and reject one reply. Compare draws in all nine languages. N3, R4 |

### Random values

Chance needs the same answer in replay, after a save and in every language.
The host owns each stream. The SDK draws from it inside the guest without a
host call per value.

- **Identify.** Declare a stable stream ID in the package. The host derives a
  server stream's key with a reviewed derivation from a secret seed, plus the
  package, realm, stream ID and an optional persistent entity ID. The secret
  seed never leaves the authority and is never reused for terrain or shared
  streams, which have their own seeds. Adding one stream never shifts another.
- **Draw.** Each invocation receives the key and a 64-bit counter. Use one
  versioned counter-based algorithm for every language, chosen by Shared with
  published test vectors. Define integer ranges without bias and floating
  point conversion exactly.
- **Advance.** Return the new counter with the reply. The host stores it only
  if it accepts the reply. A rejected, late or lost reply leaves it unchanged.
  Refuse a counter that moves backward or beyond the declared draw limit.
- **Save and replay.** Store the algorithm version, seed and counters with the
  world. Replay and host transfer continue from them. An upgrade keeps the old
  algorithm for existing streams until an explicit migration.
- **Keep secrets.** Never send a server stream's key, counter or future draws
  to a client. Prediction uses a separate stream declared as shared, for
  results that may be known early. Presentation uses a local client stream.
- **Stay in bounds.** These values are predictable to anyone with the key.
  Never use them for credentials, tokens or other security decisions.

Compare the first 1,000 draws of each type with independently produced vectors
in all nine languages. Include both range ends, a zero-width range, counter
wrap refusal, save and restore between two draws and one rejected reply. As a
control, a stream that advances after rejection must fail the comparison.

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
   Review each operation, return and callback for realm, phase, rights,
   affinity, lifetime and cost.
3. Classify the gap. A reusable gameplay operation follows the
   [Rust owner and Bevy proof](bindings.md#module-ownership). An editor
   contribution belongs to its authoring owner and runs only there. A material or
   prefab belongs in assets. A cooker or Git action stays in authoring tools.
   ECS storage, GPU devices and database connections stay internal. For a
   deferred or excluded request record why, the affected task and the
   condition for reconsideration. Keep a blocked required task visible.
4. Before adding a call only for speed, profile the guest version of the work.
   This covers batched transforms, casts, vectors, noise, meshes, sorting,
   codecs and spatial queries. Add one bounded batch operation only when the
   measured gain exceeds its crossing and copy cost. Give it a stable result
   order, declared cost and per-item errors. Leave game policy in the guest.
5. Define a new public operation once in its [feature schema](abi.md#one-definition-per-feature).
   Generate the C declarations, Rust records, nine language bindings,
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

Keep this end-to-end proof alongside the [99 language and exercise pairs](acceptance.md#gameplay-editor-and-services).
Apply [binding acceptance](abi.md#binding-acceptance) and the relevant row
checks before advertising an operation on a target. Follow the existing
[qualification order](delivery.md#qualification-order) and
[release rules](acceptance.md#release-and-compatibility).
