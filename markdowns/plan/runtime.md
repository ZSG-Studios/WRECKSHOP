# Live multiplayer and addon contracts

[Plan](README.md) · [Core game](core.md) · [Audit](audit.md) · [Authoring](editor.md) · [Packages](packages.md) · [Acceptance](acceptance.md)

## Who owns what

In the planned runtime, the native Rust platform loader is the sole gameplay integration with Bevy and its libraries. Editor play, clients and servers load all executable experience, mode and addon logic as Wasm guests through the same [versioned public C ABI](core.md#wasm-gameplay-boundary). This includes Sandbox and every other first-party project. Only data, assets and WESL travel as non-gameplay payloads.

| Owner | Responsibility |
| --- | --- |
| `engine/bevy/` | One ECS world per running simulation, schedules, transforms, assets, state, input, presentation and diagnostics. Separate preview and prediction worlds when isolation is needed. |
| `game/shared/` | Own reusable platform types, protocol registration, package identity, schemas, clock configuration and physics integration. Compile shared source into each consumer. |
| `game/server/` | Admit input, manage membership and permissions, validate guest proposals and commit authoritative effects. Own Rapier state and persistence. A listen host uses the same server path. |
| `game/client/` | Supply local input, focus, camera controls, presentation, interpolation, UI, audio and opt-in prediction. Keep distinct identities for camera, controlled character, seat, player and connection. |
| `game/runtime/addon-host/` | Resolve packages and realm profiles, manage workers, prepare snapshots and route guest requests to the Rust feature owner. Correlate replies with the originating instance. |
| `game/runtime/addon-worker/` and `game/runtime/bindings/` | Execute guests in isolated instances and agree with the host on the wire layout. Keep `wreckshop-worker` and its existing validation modes working. |
| `sdk/` | Public ABI, generated contracts, language adapters, diagnostics, examples and shader contract. Do not expose Rust memory layouts, Bevy entity internals or private Sandbox functions. |
| `addons/<language>/<type>/` and `experiences/<id>/` | Guests decide gameplay rules and interactions. Experience profiles select the mode, package versions and realm assignments. Shared guest source runs with separate stores and state in each realm. |
| Native Rust editor | Own GPUI, the Bevy viewport, project transactions and authoring guest lifetimes. Start gameplay through the standard platform loader. |

## Selected project and Play

Creators target the [WRECKSHOP SDK](creator-api.md). The native game
loader takes a snapshot of the selected project revision, experience,
mode, ordered addon graph, provider versions, effective settings and
realm profiles. Resolve required inputs before starting. A missing
provider names the dependency chain and leaves the previous selection
intact. Never substitute movement, Sandbox or a default profile.

- **Load.** Record the actual package and module identities, settings and
  active providers by session and realm. Match the [resolved locks](packages.md#resolution-and-permissions)
  in editor Play, CLI runs, standalone, listen and dedicated sessions.
  Select a second profile with a different provider and setting. Check
  both the loaded value and the changed game behavior. Reopen the earlier
  capture and verify it still describes the first session.
- **Author.** Run every creator-written development tool and editor
  extension as a Wasm guest, including C++ compiled to Wasm. Select and
  activate each tool locally. Use the [editor operation set](abi.md#authoring-and-gameplay-operations)
  of the common public ABI for commands, panels, inspectors, gizmos,
  imports, undoable edits and typed diagnostic queries. No creator DLLs,
  Bevy links, direct world access or arbitrary engine API mirrors.
- **Stop.** Stopping Play ends the session, gameplay instances and their
  subscriptions. Apply a live change to authored data only through an
  explicit undoable edit. Disabling a tool retires its handles and callbacks
  independently. Check that gameplay, including preview, exposes no editor
  calls. Reopen and rerun the same saved project [without the tool](sdk-tests.md#wasm-authoring-tools).

**Trace a result.** Use [typed diagnostics](diagnostics.md#find-the-cause)
to follow an addon request through worker, Rust owner, Bevy effect or
refusal and peer observation. Record session, package, operation, request,
realm, tick or frame, and source when available. Expose typed inspection
and debugging for a selected entity, its field origin and last change.
Compare a slow guest, a queue backlog and a slow host operation. Match the
GPUI, CLI and authoring guest views of one capture. Show unavailable and
dropped measurements. Repeat with capture off and require identical game
state and event counts.

## Before the first session

Follow [stage 0](delivery.md#first-run-and-parallel-work). N0 inventories
available inputs. Complete N0-REG layout migration before adding workspace
members, changing the loader or adding fixtures. Record R0 consumers and
run three independent controls before live movement.

1. **0A.** Use only the Bevy world, transforms, scheduling and task support
   needed for the hierarchy below. Verify the dependency graph and loaded
   modules. No content loader, package, addon framework, SDK, worker process,
   database, window, GPU or renderer. Keep the snapshot in memory.
2. **0B-REF, Rust subset.** Check exact [movement v2 bytes](#keep-the-existing-movement-abi),
   the scalar masks, bounds, rejected input and a subsequent valid exchange
   in the isolated worker. The full language and worker matrix closes later.
3. **Loader.** In a separate application, preserve offline `--catalog`.
   Start and exit a blank experience with no Sandbox files, guest instances
   or package callbacks. Exercise the menu and camera. On the same platform
   binaries select movement and verify the requested Rust module and profiles.

**World identity.** Use persistent world, entity and asset IDs for data that outlives a process. Resolve a live handle against world epoch, owner, slot, generation, kind and realm. Keep these details in the host registry wherever ABI v2 lacks a field. A client connection or Bevy entity index alone cannot name persistent state.

**0A world test.** Create A at (2, 0, 0) and child B at local (0, 3, 0).
Check B at world (2, 3, 0). Reject a cycle without changing either object.
Detach B preserving world pose. Destroy A, reuse its slot for C and refuse
A’s old nonzero handle. Snapshot B and C in memory. Restore into a fresh epoch.
Resolve stable IDs again and reject every old handle. Run with one and
multiple Bevy task workers. Deliberately vary job completion order and
record that it changed. Match canonical state and event order, excluding
transient IDs. Report the first difference and verify clean shutdown.

**Units and time.** Start with metres, kilograms, seconds, radians, right-handed Y-up and forward −Z. Display editor angles with explicit units. Distinguish simulation ticks, wall-clock deadlines, presentation frames and audio time. Carry quantization and origin in the schema. Test transforms at origin shifts, parent changes and cell boundaries.

**Role split.** Keep offline catalog inspection. Today [shared networking](../../game/shared/networking/mod.rs) installs both roles together. Move role selection to startup and leave shared protocol registration in shared code. Compose client, server and test apps from explicit plugin groups. Avoid opening a window, creating a GPU device or requiring audio on the dedicated server. Check the server dependency graph as well as runtime startup. Add the Lightyear server endpoint, two connection entities, protocol version, package agreement, input message, replicated object and ownership state. Test an offline local session against the same server rules.

**Time integration.** Set Bevy fixed time, Lightyear and Rapier from one 60 Hz configuration. Use Rapier's [fixed schedule hook](../../engine/rapier/bindings/bevy_rapier/src/plugin/plugin.rs) and an explicit fixed timestep. Check phase order against Lightyear's receive, tick and send schedules. Count exactly one live Rapier step **per active authoritative space per committed tick**. Use separate counters for 2D, 3D, preview and prediction. Trace a render stall, two presentation-only frames, catch-up ticks and pause. Do not drop outstanding tick debt. Start movement in 3D. For full R4 repeat restore and correction checks in both dimensions.

## One authoritative tick

Implement these phases as ordered system sets in Bevy's existing [schedules](../../engine/bevy/crates/bevy_app/src/main_schedule.rs). Collect frame input once, consume it by tick and keep presentation work at frame rate. Count zero, one and several fixed steps per rendered frame. Separate network receive and send cadence from simulation frequency. Order the authoritative systems explicitly around Rapier in `FixedUpdate`. Ensure deferred writes are visible to dependent systems. Queuing Bevy `Commands` alone provides no transaction rollback.

| Phase | Work and observable boundary |
| --- | --- |
| Collect | Before tick N, publish its interval and admit a bounded batch of completions. Apply due committed records, session changes and queued structure in recorded order. Resolve control, discard stale route and geometry revisions and collect sequenced input. Run [navigation](bindings.md#wreckshop-movement-handoff) in `FixedPreUpdate`. |
| Prepare | Freeze the guest view for N after Collect. Label the latest completed physics sample separately. Supply only granted data. Record command order and a bounded deadline for each result. |
| Decide | Match the worker reply, recheck ownership, grants, limits and revisions, and validate every command before changing the world. A newly accepted AI goal enters the next navigation pass. Cancel or discard stale steering before applying it. |
| Simulate | Commit accepted live effects once. Keep durable requests pending until confirmed failure or application at the assigned tick. Select one motion source per controlled body. Feed an eligible steering result or player intent into Rapier before `SyncBackend`, then `StepSimulation` and `Writeback`. Run each active space once per committed tick. A rejected transaction has no effects. |
| Finish | After writeback, pass actual displacement over the fixed interval to the next agent update. Normalize contacts, update poses, queue structural work and assign stable event IDs. Supply begin-touch on the next permitted guest snapshot. |
| Publish | Replicate committed state by audience. Record separate cursors for saves, connections, diagnostics and observers. Dispatch asynchronous services with receipts. Never block the simulation indefinitely waiting for a worker, disk or network. |

Keep authoritative physics in world space. Use forces, motors and joints for dynamic bodies. Use validated poses for static or kinematic bodies and explicit rules for teleportation. Reject unsupported scaled shapes. Report late or skipped work rather than silently changing tick length.

### Time and collision checks

The server clock measures monotonic elapsed time before [Bevy’s virtual clock](../../engine/bevy/crates/bevy_time/src/virt.rs#L86)
can clamp a frame to 250 ms. Admit each interval once. Use integer or rational
accounting for authoritative ticks. Carry fractional time and outstanding
ticks across catch-up passes. Dividing one second by a rounded 16,666,667 ns
step would lose the sixtieth tick. Exclude explicit pauses and record rate
changes at tick boundaries. From an aligned start at 60 Hz, inject a
one-second stall. Completed ticks plus outstanding ticks must equal 60 for
that interval. Trace recovery to zero debt while accounting for new arrivals.
Repeat with an intentional solo pause and require zero ticks owed for the pause.

Before the first affected step, check Bevy `Time<Fixed>`, Lightyear
[`TickDuration`](../../engine/lightyear/crates/core/core/src/tick.rs#L106),
Rapier contexts and controllers, navigation and guest timing against the
effective interval recorded for replay. Round only when converting to each
consumer's representation. Never feed that rounding back into tick accounting.
The [controller](../../engine/rapier/bindings/bevy_rapier/src/plugin/systems/character_controller.rs#L154)
reads `integration_parameters.dt` before [stepping](../../engine/rapier/bindings/bevy_rapier/src/plugin/context/mod.rs#L2239)
updates it. Test 60 → 30 → 60 Hz on a moving support with debt and a partial
interval. Preserve elapsed time and charge each owed tick at its recorded
rate. At both boundaries compare the interval actually consumed,
displacement, contact impulses,
timer expiry and replay against the same recorded rate schedule.

The [Rapier schedule](../../engine/rapier/bindings/bevy_rapier/src/plugin/plugin.rs#L134)
runs character control before collider initialization and removal. The server
tags movement with the required collision revision. Synchronize affected
queries first or hold movement until the query pipeline reflects that revision.
Recheck steering after edits. In 2D and 3D add, teleport and remove a blocker
immediately before movement on consecutive catch-up ticks. Require no crossing
while blocked, resumed movement after removal and one physics solve per tick.

At Prepare, bind each guest ray or shape cast to the collision view after
Collect, with sample tick N and collision revision. Echo both on hits and
misses. If that view is not ready, return `unavailable` in the same result
slot. Never substitute an earlier sample. In both dimensions add a blocker,
teleport it along the ray and remove it before successive catch-up casts.
Verify the two hit distances and final miss. Delay synchronization and
verify `unavailable` instead of a stale hit or miss.

### Guest observations and delayed work

At tick N the host supplies current control, revisions and due changes.
Pose, contact and hinge observations carry their sample tick, normally N−1.
Before the first solve or for a replacement body, return `absent` until
a matching sample exists. After writeback at N, publish sample N for the next
guest view. Change control at N while a hinge crosses a threshold. Verify
the new controller sees the prior angle at N and one crossing at N+1, even
when both ticks run in one frame. Keep this metadata outside movement v2.

The host records each asynchronous result’s request ID, owner generation,
delivery tick, order within the tick, expiry and disposition. Replay injects
the recorded outcomes in that order without rerunning external work. Reverse
worker finish order and expire one result during catch-up. Replay must reproduce
the recorded deliveries, discarded results and canonical state.

A caller timeout ends the wait. Only the operation owner can declare a terminal
timeout after ruling out commit. Reconcile unknown outcomes by original ID.
After [durable publication](packages.md#saves-and-services), the server assigns
and records an application tick. Expose the effect to guests, physics and
replication together at that tick. Crash between publication and application,
then recover the unapplied record once before new work. Compare a lost reply
and repeated cancellation against an uninterrupted run.

Reserve the [full conflicting set](packages.md#saves-and-services) before
submitting storage work. Return
`busy` for conflicting live edits until confirmed failure or application
at the assigned tick. A wait timeout never releases the reservation.
In STORE-02 stall a pickup, then try to move and destroy the item while
another entity advances. Check both edits remain busy through publication,
failure leaves the item available, and restart reconciles pending writes
and applies committed records before reopening the world.

Before handoff or shutdown, the server stops new work for the retiring owner.
Set a drain deadline, finish admitted work or cancel where possible and retain
unresolved durable IDs for reconciliation. Fence late callbacks by generation.
At the deadline report outstanding work and hold a transition that still
requires it. Test a stalled job and a late receipt. Other owners keep running,
the retiring instance receives no new callbacks and no operation commits twice.

## First playable session

This is a planned stage 1 test on Windows hardware after the [three controls](#before-the-first-session).
Run one authoritative 60 Hz headless host, one supervised server worker and
two separate graphical clients. Keep the [catalog](../../game/runtime/addon-host/mod.rs)
and [worker checks](../wasm.md) usable. This first session supplies partial
N2, R4 and PLAY-02 evidence.

1. **Prepare.** Build `movement-rust@0.1.0`, capture its exact module identity and resolve [movement](../../experiences/movement). Start a headless host, an isolated worker and graphical client A. Reserve a separate fresh process for B. Record role, platform, source, profile, module, protocol and tick rate. Each client shows a camera, floor, visible object, ownership and connection state.
2. **Bind.** Run the [unchanged Rust fixture](../../addons/rust/movement/shared/src/addon.rs) in the server worker. Both [client](../../experiences/movement/client/profile.toml) and [server](../../experiences/movement/server/profile.toml) profiles select it. The first proof requires live server execution. Show replicated results in both clients and report client guest execution separately as pending until tested. Any client instance has independent state and presentation rights only.
3. **Move.** As a first implementation, use a position-controlled kinematic object with a collider on a marked X lane and a fixed sensor. A requests control and moves right. The host applies a small fixed displacement only from an accepted guest reply. After A enters and leaves the sensor, stop the object and launch B with no session history. Check its first baseline against the host’s position, ownership, revision and hit count at the covered tick. No earlier cue plays. Release A’s control and let B drive the same object through a second entry. Report each acknowledged begin once.
4. **Compete.** Send conflicting requests from A and B in one tick. Resolve the winner by a documented stable ordering. The loser receives a reason. Repeat with swapped roles, repeated input and a disconnect while holding control. Require one owner and one movement per accepted input.
5. **Observe.** Compare authoritative and last-confirmed positions in integer millimetres at the same tick after delivery, independently of interpolation. Match ownership, revision and contact counters. Keep a short trace tying input, guest output, committed effect and each client observation together. Use host-side tick and request IDs. Test guest profiling spans and counters later through the SDK.
6. **Disprove a bypass.** Repeat the same input with the addon disabled and then with movement denied. No input-driven displacement is allowed. Repeat with permitted movement and hidden position or contact. Observe zeroed withheld fields. Restoring the grant must permit movement again.
7. **Recover.** Test denial, stale handles, atomic host rejection, bad replies and worker loss below. Keep unrelated host work running. Disconnect B, move the object with A and reconnect B. Deliver the current baseline without replaying old contacts. Add a third late observer for construction. Exercise loss, jitter, duplication and reordering for full R4.
8. **Qualify.** Report first divergence, pending work and a verdict per participant. Follow Windows with Linux CPU, worker and headless checks. Keep loopback, two-machine LAN, cross-play and physical GPU evidence separate. Full R4 requires the declared supported load. Record the [three performance verdicts](acceptance.md#performance-method) from this milestone, including unavailable stretch workloads.

**Contact setup.** The pinned [Rapier defaults](../../engine/rapier/bindings/bevy_rapier/src/geometry/collider.rs) omit kinematic versus fixed collisions. Include `ActiveCollisionTypes::KINEMATIC_STATIC` for this pair and enable `ActiveEvents::COLLISION_EVENTS` on the sensor. Check both entry and exit events. Hold the body inside for several ticks and verify only one hit. Repeat with that pair disabled as a negative control. On restore, establish existing overlaps before delivering new entry events.

### Keep the existing movement ABI

The [C header](../../sdk/abi/abi.h) describes two 48-byte records, each twelve little-endian 32-bit words in a 64-byte private exchange region. Preserve `egp_buffer`, `egp_exchange` and ABI v2 to reuse all eleven fixtures. The [Rust bridge](../../addons/rust/movement/shared/src/bridge.rs) expects nonzero owner, generation and sequence, an X coordinate from −9000 to 9000 mm, direction −1, 0 or 1 and a begin-contact bit. Keep reserved words zero and counters within range.

The guest echoes direction, observed X and granted actions, advances a step counter and acknowledges contacts. It does not compute a world pose. The host maps a valid direction to a bounded lane step and owns collision response. For a reproducible first trace try 10 mm per tick at 60 Hz, stopping at the lane ends. Test the limits and both signs. Document the chosen stride in the fixture. Do not add fields to v2 to carry session, tick, target or multi-command data. Correlate them in the host exchange.

**Portable regression to add.** The [worker check](../../game/runtime/addon-worker/src/check.rs) has valid cases for masks 7, 0 and 3. Exercise all eight legal masks. For mask 5 the host grants movement and contact, hides a real position of 750 mm and sends zero in its place. Use EGP Technical §2's vector below. Offsets 24 and 28 are signed and the position and direction swap places in the reply.

```text
request  48  2  7  3  11  5   0  -1  1  4  1  0
reply    48  2  7  3  11  5  -1   0  5  2  1  0
```

Reject a reply containing the hidden position. Verify the sequence, counters and world are unchanged. Accept the corrected reply once and reject a replay. Preserve separate tests for valid scalar exchanges, host transaction groups and any future guest group protocol.

### Required fault evidence

| Case | Expected observation |
| --- | --- |
| Missing or revoked grant | Refuse an unauthorized effect even if the request was prepared before revocation. Unrelated peers still advance. |
| Stale handle | Destroy and replace the target, then deliver a previously valid reply for the old generation. The replacement and both views remain unchanged. Repeat across restart and reconnect. |
| Atomic rejection | Use a host test transaction with a valid first intent and invalid second intent. No partial transform, counter, contact, event, receipt or replicated change. A control with both valid commits once. ABI v2 returns one record, so test grouped proposals at the host boundary. |
| Malformed, late or duplicate result | Reject wrong correlation, out-of-range fields, invalid actions and expired results. Track the reason and discard duplicate effects. |
| Worker loss | End only the test worker mid-request. Keep the host responsive, discard uncommitted guest proposals, reconcile outstanding durable requests, restart with a fresh generation and last committed state, then complete a new request. No old response or sound may reappear. Exercise a bounded retry limit and visible disable state. |
| Isolation | A failed store or invalid batch leaves other packages, private data and authority untouched. Record cold start, first response, recovery time, peak memory and remaining work. |

For stage 1 measure isolation against live host and client work. Repeat
with an unrelated active package under N2. Add durable receipt recovery
with STORE-01 and STORE-02. A pending later case earns no early pass.

## From movement to construction

At stage 2, first trial the required C++, C# and Luau guest operations. Use minimal Sandbox and blank-mode fixtures built with the ordinary SDK for partial construction checks, early speech tests and transfer probes. At stage 3 repeat the gate and reuse checks in [matched editor Play, dedicated and packaged development sessions](delivery.md#development-candidates), including launcher and standalone. Retest construction checkpoints at supported load in STORE-02.

- Build spawn, grab, rotate, snap, freeze, duplicate, weld, hinge, remove and undo as public operations. Record actor, affected IDs, previous state and revision. Reject excessive range, quota overflow and undo after conflicting edits. Keep private undo history scoped to its owner.
- Build a gate with a replaceable C++ tool compiled to Wasm. A C# sensor in the managed Wasm guest emits a typed threshold event. A separate Luau alarm plays one sound per crossing. Save partly open, restart and reconnect. Verify the joint, ownership and pose without replaying the cue.
- Let two builders share a mechanism, transfer control during a drag and revoke it before commit. Try one selection that includes a non-editable part. Verify the whole action is refused, a conflicting undo changes nothing and restart restores the recorded ownership without restoring an expired drag.
- Use one unchanged sensor digest on the Sandbox gate, a steering arm in a vehicle course and a rotating bridge in a puzzle room. Author the three experiences independently with no sensor-specific game code. Remove the alarm and demonstrate a working gate and sensor. Swap the tool through its public contract. Run the same race mode and checkpoint framework in Sandbox and the vehicle course without edits. A closed experience refuses activation for its world even when the mode is compatible.
- In a separate provider swap, have a second author independently implement a compatible replacement for the C# sensor. Select it through the profile. In launcher and standalone play, record both provider digests and verify the alarm and experience digests stay unchanged. Cross the threshold once with each provider and observe one event and one sound, with no callback from the retired provider.
- Expand Sandbox to precision alignment, grid and angular snapping, collaborative ownership, blueprints, vehicles, seats, steering, motors and suspension. Paste a contraption twice with remapped IDs, rebind external references explicitly and delete one copy independently. Race two drivers for the same seat and cross a cell boundary. Revoke control on voluntary exit or disconnect. Allow immediate takeover by an eligible driver without consuming any stale input from the previous one.
- Qualify compact static building blocks, dirty-region collision and replication, streamed cells, support and damage, bounded collapse and resumed destruction separately. Keep gameplay fragments authoritative. Test these workloads independently from the dynamic yard.

## Creator API and networking

**Contracts.** Define named provider slots for movement, spawn, tools, HUD and round rules. A blank mode runs with a free camera and none of the Sandbox defaults. Support independently replaceable health, combat, inventory, camera, interaction, objectives, weather, teams and navigation behavior. Expose typed queries, read views, commands, events, cancellations and asynchronous receipts. Generate bindings, examples, diagnostics and documentation from a shared schema. Trial missing primitives with a second use case.

**Actions.** For operations open to addon modification, gather read-only decisions and permitted modifiers, recheck the combined proposal at commit and notify observers after success. Use ordinary Bevy systems for internal work. EGP's handler names and global dispatch conventions are optional. A late refusal leaves no partial change. A failed observer cannot reverse a committed action. Separate rights to use a contract on one's own object, attach it elsewhere, read and write fields, listen, send, check and modify. Return one result per batched ray or shape query in input order, including miss, invalid and unavailable. Break equal-distance ties by stable identity.

**Execution.** A linked library shares its consumer's rights and budget. A runtime service is a separate owner with typed requests, timeouts and versioned replies. Content-only packages need no code instance. Bound CPU, memory, events, requests and outstanding work by owner and realm. Share verified compiled code where possible, never mutable guest memory. Compare serial and parallel execution on the same input with deterministic commit order. Track deployment bytes separately from incremental live memory and runtime cost.

**Memory measurement.** For each language, run the same workload per owner at every active store count from 1 through 16. Touch private state and record steady and peak private commit across the host and all workers at each count. Report incremental bytes per store as `(steady bytes at 16 − steady bytes at 1) / 15`. Compare matching platforms and profiles. Record cold and warm conditions, mixed sessions, parked state and wake cost separately.

**Language scope.** Keep Rust, C, C++, Zig, Odin, C3 and AssemblyScript direct guests. Keep C# on managed .NET 11 Mono WASI, Luau on its guest interpreter, JavaScript on QuickJS and TypeScript compiled to JavaScript for that runtime. Test every package independently. Qualify actual SDK behavior, cold and warm starts, park and wake, recovery and live instance scaling for each advertised language. A shared runtime download alone cannot prove a shared memory saving.

**Replication.** Default fields to local. Declare authority, recipients, precision, cadence, priority, history and prediction separately. Register these contracts through Lightyear and its Replicon backend. Provide a byte and history estimate. Give control and acknowledgements priority over bulk state, downloads and transient voice. A baseline includes visible cells, entities, constraints, ownership, active tools and animation. Bound deltas until acknowledgement. Discard obsolete views on relevance or role changes. Test idle clients, loss of history and resync.

**Prediction.** Start shared assemblies with server simulation and client interpolation. Add local movement and grab-target prediction after measuring corrections. Restore only the opted-in prediction world, including related joints, contacts and proxies, then replay unacknowledged inputs. Never rewind the live simulation. Query bounded historical shapes for adjudication. Deduplicate predicted effects by identity. Delay irreversible rewards and saves until confirmation. Capture the first divergent tick across platforms without assuming bit-identical physics.

## Public gameplay contracts

Use the [creator API map](creator-api.md) to check a complete original
game from empty project through multiplayer, save, reconnect and replay.
Include its own controls, camera, UI, world rules, audio and end condition.
Reuse an unchanged addon in a second independently authored game. An
operation that requires native edits, private hooks or Sandbox leaves the
exercise open.

Creators can [publish a service](contracts.md) such as crafting entirely
in Wasm. Resolve its declared contract to the selected guest. Prove
replacement and replay under PLAY-03 and PLAY-04. For a missing platform
primitive, record the failing task, realm and second use. Try composition,
then follow [module ownership](bindings.md#module-ownership) to implement
the operation once. Prove its Rust owner through Bevy before exposing it
on the public Wasm C ABI. Keep modes, overlays, linked libraries and
services on [one package model](packages.md#one-package-model).

**Reading a hinge angle** · [Proposed SDK calls in all eleven languages](abi.md#reading-a-hinge-angle)

1. Give the Rust physics module sole ownership of the read through the Rapier bindings. Use the existing Bevy plugin or a thin adapter for any missing integration. Pure tool functions can run without a plugin.
2. In headless Bevy, rotate a known hinge and verify the signed angle in radians after physics writeback. Check that a removed hinge returns a stale-handle result.
3. Publish that read through the public Wasm C ABI. The loader resolves the opaque hinge handle and returns the approved snapshot value through the generated SDK. Test the same operation from a Sandbox gate and a puzzle bridge. Each guest chooses its threshold. Motor changes require a separate command. Leave [movement v2](#keep-the-existing-movement-abi) unchanged.

**Removal check.** Build without the optional hinge feature. Omit its systems, registrations and exclusive dependencies. Keep operation IDs reserved and omit the capability from discovery. Report the missing requirement before activating a dependent package. Optional callers receive `unavailable`. Run an unrelated experience unchanged and verify that removing Sandbox alone leaves the bridge working when the feature is enabled.

| Contract record | Fields and behavior |
| --- | --- |
| Published operation | Stable ID, version, receiver, side, legal phase, field types, units, precision, defaults, bounds, audience, ownership, cost, refusal reasons and deprecation status. Define round-trip behavior for unknown optional fields. |
| Invocation | Host binds caller, actor, role, world and instance generations, tick, operation and request IDs, target revision, authority term, lock, policy revision, expected providers, deadline and reservation. Do not take caller identity from a guest. |
| Handle | Opaque and scoped to owner, kind, realm, generation, phase and expiry. Revalidate for every callback and completion. Allocate provisional objects only in the pending edit. Publish handles once committed. Retire exhausted generations. |
| Completion | One authoritative terminal outcome with request ID, reason, charged work, commit and application ticks where applicable and optional permitted source span. Pending and caller wait expiry are nonterminal. Distinguish denied, stale, invalid, exhausted, timed out, cancelled, incompatible and unavailable. Withhold private details. |

Generate public bindings and examples from the approved subset of these records. Include a C header, language types and callable adapters for every supported SDK, editor metadata, diagnostics and reference pages. WIT may describe the surface to tools. Keep the game on core Wasm modules. Version the SDK, package format and network protocol independently of the movement test's v2. Specify alignment, offsets, UTF-8, lengths, numeric limits, optional fields, cancellation and ownership for any new wire record before adding it. Use portable values for cross-package calls. No shared native layout, runtime object or borrowed mutable view may cross the boundary.

**Transaction example.** Two players grab one object. Each accepted request gets a stable ID. Resolve the actor and expected object revision before callbacks. Collect required decisions and typed modifiers on the same frozen view in bounded rounds. Never block on a nested guest call.

Sort by phase, system, provider order, package ID, logical entity ID and
sequence, then by stable actor ID and the full [action key](#correction-and-reconnect-checks)
in ascending order. Coalesce identical retries and return the recorded
outcome once settled. Reject changed input under the same key. A deliberate
repeat uses a new sequence even when the payload is identical. Give both
players the same sequence and action in one tick. Reverse packet arrival
and worker completion independently. Require the same winner, loser reason
and single physics command in every run.

Use the declared rounding and overflow rules, rejecting nonfinite results. Recheck the read set, grants and provider revisions. Exactly one valid winner can acquire the grab and create its physics command. An old disconnect cannot release the new owner's grab. Denied work consumes its budget. Notify observers once by transaction and observer. Their own subsequent requests enter a later phase.

**Creator proof.** Keep three kinds of evidence.

1. Under N2 use the staged SDK to execute independently built guests through
   the real loader and worker. Start with Rust, then C++, managed C# and
   Luau, then the remaining seven languages. Compare the same live read,
   accepted change, refusal and recovery. Extend coverage as services land.
2. For each public SDK operation run [self-testing Wasm packages](sdk-tests.md#two-independent-verdicts)
   in all eleven languages and applicable contexts. Compare internal
   assertions with independent observations of Bevy state, peers, durable
   effects or device output. Check both against separately authored results.
   A false pass with no effect must fail externally. Report a pre-start
   refusal by its diagnostic, zero starts and zero effects. Exercise editor
   operations in the authoring host and verify their absence in gameplay.
3. Separately record all 121 language and [exercise](acceptance.md#creator-exercises)
   pairs. Include an initial scene, rights, providers, trace, expected
   events, a denied variation and a guide. Test as a game and independent
   addon where applicable. Repeat in preview, standalone and networked play.
   Verify the installed SDK under TOOL-01, CREATOR-01 and CREATOR-02, then R5.
   Test unchanged guest packages on mobile clients at their release gates.

Track actual prior-minor binaries under COMPAT-01 when available and the
promised range under V1-01. Keep [service cases](coverage/technical.md#t338--7--native-services-exposed-to-creators)
and mixed-language composition distinct from binding coverage.

## Guest lifecycle and conformance

Daybreak owns the isolation, admission, permission and failure-containment design and review. Require equivalent protections on each client and server platform. A path stays blocked while those guarantees remain unverified. Keep creator-asset processing and speech separate from guest execution.

1. **Prepare.** Match exact guest module, optional payload, approved runtime, ABI and toolchain. Require only declared imports and explicit initialization. Verify independently built packages without developer SDKs installed. Recreate workers from verified inputs. Initial compiled code reuse is private to an eligible process.
2. **Run.** Separate owner stores, grants, memory, clocks, random state and failure accounting. Bound compilation, messages, resident data, compute, requested native work, expansion, network and GPU use per owner and in aggregate. Track active work and deadlines independently of fuel. Request cancellation of overdue work and reconcile pending commits. Multiple independent owners must keep making progress.
3. **Recover.** Discard incomplete guest proposals and expire their incarnation. Reconcile unresolved durable requests. Reconstruct from declared records. Keep required guards unavailable until restored. Repeated failure returns the user to a safe menu or the operator to maintenance. Do not substitute in-process gameplay. Only preview may reload a validated dependency group in place.
4. **Measure.** Replay all eight scalar masks and boundary cases, then compare any separate grouped protocol at widths 1, 4 and 16. For pure transitions trial sixteen logical owners with two live stores and at most one cold wake per frame. Renew generations on wake. Stateful interpreters, closures and managed heaps stay resident until a distinct state migration proves equivalent behavior.
5. **Demonstrate.** Keep one reproducible eleven-language 3D scene with declared owner and body counts. Compare interactive, headless, finite and GPU results from the same inputs. Include reset, contact, skips and four distinct views of behavior, startup, timing and live memory. Record missing counters. Preserve the original seven- and eight-owner counts only as separate comparisons.

### Managed guest checks

The [current worker](../../game/runtime/addon-worker/src/check.rs) and [managed reactor](../../sdk/runtimes/dotnet/reactor.c) define a development fixture. Keep its EGPD v1 data checks, private assemblies, expected entry and framework inventory separate from production admission. An image prefix cannot establish that an assembly is admissible. Require a separately verified matching runtime, package contents and feature receipt. Compare the full untrimmed .NET 11 or newer guest with deferred loading only when the same libraries and behavior remain available.

The current worker expects the complete `0xffff` diagnostic mask. EGP's `0xefff` alternative treated compression as optional. Preserve the stricter current fixture. Report collections, LINQ, events, exceptions, reflection, async, JSON, UTF-8 streams, regular expressions, numerics, date arithmetic, GC survivors and compression separately. Record the three denied ambient-access cases independently of positive library features. Test project references, generics, virtual dispatch, delegates, surviving objects across collection and two owners with independent counters. A failing peer cannot disturb the other. Measure first-use, warm and private memory costs again after each runtime change.

Use the [reference cases](coverage/technical.md#t69--required-egp-wasm-reference-cases) and [budget comparisons](coverage/technical.md#t95--language-adapters-and-budgets) as controls. EGP allowed one table in its comparison. The current development worker permits two. A diagnostic fuel limit, the 2 MiB active memory experiment, a 4 MiB payload ceiling and a 64 MiB linear memory bound describe different quantities. No provisional number establishes production eligibility.

## World services

| Service | Core behavior | Decisive check |
| --- | --- | --- |
| Identity and editing | Preserve persistent IDs and distinct slot, owner and epoch identity. Reserve resources and resolve all links before a multi-entity change. Track separate observation, save and per-peer change cursors. | Exhaust a small generation counter, interrupt a paste and remove during iteration. No old handle, half-joint or lost observer update. |
| Coordinates | Use x/y/z/w quaternions, column vectors and an explicit matrix layout. Convert assets once. Separate far-world coordinates from render-local offsets if precision trials require it. | Match a known transform, heading, normal, winding, depth and collision through cooker, Bevy, Rapier and SDKs. Refuse unsupported shear and scale. |
| Input and camera | Map named actions per local player and show current bindings in prompts. Route once through protected controls, modal, tool and world in that order. Choose first-person, third-person or temporary cameras per view by priority and stable tie. Pick against the last displayed view, projection and viewport. | Rebind, unplug, type, unpause or lose focus while dragging. Check press, hold, cancel and release. Test camera cuts, collision, resize, moving targets and a private object behind cover. The server rechecks intent. |
| Time | Persist timers by scoped ID, cause, version, target and simulation due time. Recheck authority at delivery. No persisted grant or closure. | Pause solo simulation with UI still responsive. A player's menu cannot pause a shared host. Respawn after five simulated seconds across a save and tick-rate change. |
| Animation and audio | Bevy owns clip state, masks, blending, attachments, playback and buses. Assign one root-motion writer. Server ticks own hit windows. Bound voices, decoding and buffers. | Interrupt blending, skip a rendered frame, test IK and ragdoll transitions, join late, change audio devices, mute a queued cue and unload its cell. |
| AI and environment | Native path queries, traversal links, spatial senses and state transitions feed authorized game tasks. Track tile versions, changed obstacles, radius, partial paths, replans and cancellation. | Lose a target during a path, cancel once, restore explicit state and display the reason. Different frame pacing leaves authoritative weather unchanged. |
| Cells and construction | Stage dependencies as a group. Distinguish loading, collision-ready, simulation-ready, visible, failed and retiring states. Keep cross-cell mechanisms under one authority. | Reverse at a boundary and cancel obsolete loads. Hold at the last safe position if collision, bindings or required navigation are missing. A camera alone cannot make an unloaded world active. |

**Client mix fixture.** Move a spatial loop behind a closing door while a
streamed track plays. Add remote voice and local synthesized speech. The
client mixer applies distance and occlusion to the source, independent
effects, stream, voice and speech volumes, then master gain. Declare voice
limits, priority, ducking depth and recovery time before the run. Saturate
low-priority sounds and verify the selected foreground cue remains audible,
background gain falls and recovers once, and muting each bus changes only
its intended output under the declared mix rules. Capture per-bus levels,
active voices, stream position, underruns and cue IDs. Cancel speech, unload
the emitter and switch output during streaming. Require one active output,
retained settings, bounded buffers and no repeated or canceled cue. Repeat
after reconnect with the same event IDs.

**Schema changes.** Preserve stable field IDs across renames. Migrate unit, type and default changes explicitly. Round-trip unknown optional fields. Reject unknown required fields before activation. Keep independent changes for insertion, enable, disable, sparse membership, buffer slices, removal and slot reuse. A save, diagnostic read or one peer’s acknowledgment cannot consume another reader’s changes.

**Activation and retirement.** Publish required links together before callbacks. Initialize once on construction and notify once per activation generation on restore. Preserve optional unresolved references as unavailable until identity and access match. Remap local IDs when adding the same scene twice. Carry only declared persistent roots to a new level. Cancel nonpersistent jobs, subscriptions, timers and handles before releasing their data. Wait for readers and GPU completion outside the tick. Define whether each dormant system freezes or advances analytically within a limit.

**Capacity.** Coordinate Bevy task pools, physics, content, guest processes and inference within available CPU time. Producers reserve bounded queue capacity. A slow reader may lose an obsolete presentation frame, never a committed action. Track tick debt, bytes in flight and queue age. Under sustained pressure throttle optional prefetch and maintenance, then limit expensive new pastes or physics spawns, then visibly change rate only as a last resort. Preserve accepted work, log the effective tick and rate, then restore 60 Hz first, reopen physics capacity and drain background tasks in bounded batches. This recovery trace is separate from a full-load pass.

## Network and authority

Use [Lightyear's shared registration](../../engine/lightyear/crates/core/lightyear/src/shared.rs) and a single replication backend. Keep authoritative components in Bevy. Generate or register only opted-in fields. Budget acknowledgments and baseline repair independently of voice and downloads. Bound retries. Age lower-priority updates to avoid starvation. An idle receiver still acknowledges. Filter fields by audience before serialization and invalidate queued fragments when membership changes.

- **Admission.** Match the server, mode, schema, policy, exact target lock and session generation. Keep progress UI distinct from facts the server may rely on. Directory and verified account identity are separate. Direct and LAN play remain independent of Steam when locally eligible.
- **Visibility.** Track acknowledgment per entity and recipient. A consistent baseline records the covered change sequence. Apply only later deltas for the same generation and audience, once. Rebaseline on lost history. Test a creation and deletion during resync, confirmation before the predicted entity exists, delayed events after removal, repeated reconnect and a reset while joining. Require no orphan entity, ID collision, stale recipient or duplicate effect.
- **Replay.** Retain the complete authorized correction set and its inputs, random state, slot generations, contacts, trigger membership, moving support poses and dependency versions. Match a predicted spawn by the stable player action key below. Restore and replay only in isolation at a matching quantized tick and acknowledged input frontier. Express movement relative to moving supports. Reconstruct every required body and joint in a predicted vehicle’s connected assembly. If any history, contact, dependency or version is missing, suspend prediction for that set and request a fresh baseline. Server history is bounded and read-only. No extra impulses, duplicate sounds, awards or damage.
- **Transfer.** Preserve logical server and session identity, current assignment, checkpoint, journal, timer state, input acknowledgments, permissions, bans, undo ownership and receipts. Change term, endpoint and connection generations. Recheck eligible consent and transferable state. Do not transfer personal credentials or operator powers. Keep package identity unchanged and notify SDK observers after takeover. No authority follows from elapsed time or a directory entry.
- **Failure.** Compare three peers split across a host loss, an undecidable two-peer case and a separately coordinated session. Require exclusive authority for admission, durable writes and external effects. Halt disputed writes and explain loss of readiness. Predeclare participant counts, devices, network conditions, workload, failure point and continuity limits. Compare host loss during grab, weld, item transfer and save to a matched uninterrupted run. Record every attempt, authoritative tick progression, worst input-to-result gap, visible frame intervals, missed inputs, correction size, audio, recovery time, bandwidth and standby cost. Continued local animation over a stalled world cannot establish seamless migration.

### Correction and reconnect checks

The pinned [Lightyear correction loop](../../engine/lightyear/crates/replication/prediction/src/rollback.rs#L1329)
runs `FixedMain` again. Give prediction its own world or gate all live systems
during replay. Replay recorded movement intents against the matching collision
state. Do not advance live Landmass agents, drain live completions, tick the
authoritative Rapier world, commit guest actions, persist records, send packets
or replay presentation cues. Close a door and replace its navmesh during a
correction. Assert one live update per committed tick. Missing historical
geometry for a replayed intent requires a new baseline.

**Guest prediction (R4, C03, C07).** Through the [creator API](creator-api.md#play-a-round),
declare a correction owner, versioned state and replay inputs for each
predicted action. The client guest receives the action ID, phase, tick and
confirmed revision. Distinguish speculation, correction, confirmation and
cancellation. Restore declared guest state or reconstruct it deterministically
from a checkpoint and ordered inputs, including recorded completions. Keep
the live guest separate from replay. If neither path is available, run the
gameplay authoritatively and present confirmed results. Arbitrary Wasm
memory, closures and managed heaps need no rollback support.

Have a guest spend its last jump on a moving platform while the server
observes a different support pose and rejects the jump. Correct, replay,
then reconnect and try a valid jump. Compare the remaining jump count,
next accepted action, pose and cue IDs against an authoritative control.
Repeat with a missing dependency and a guest without replay support.
Require a fresh baseline for the incomplete set and continued authoritative
play for the latter. Run the applicable cases across all eleven languages. Use the [two SDK verdicts](sdk-tests.md#two-independent-verdicts) to compare guest reports with independent world and peer observations.

Start with a local player connected to a distinct server world for the
listen-host comparison. Compare input, ownership, confirmed transforms and
one-shot events for the local player and a remote player against dedicated
play. If using Lightyear's [same-world host](../../engine/lightyear/crates/replication/replication/src/server.rs#L75),
account for the local visibility path and [absence of host prediction](../../engine/lightyear/crates/replication/prediction/src/plugin.rs#L32).
Verify actual replication independently on a remote client.

On ordinary reconnect replace the old connection generation, release seat
control and temporary leases, preserve the player ID and send a fresh baseline.
Delay an old input and disconnect notification until after reconnection.
Neither may affect the new session. After takeover, refresh the directory
destination and expire stale invitations before accepting new joins.

**Actions across succession (OPS-02).** Scope the action key to the logical
session generation, stable player ID, input stream epoch, sequence and action. Add an ordinal for each predicted spawn. Keep it across a qualified takeover even when the link
generation and authority term change. Start a fresh stream for new inputs
after ordinary reconnect. Resolve old pending actions by their original IDs.
The server retains the acknowledged frontier, ordered pending input window
and outcomes through the supported retry window. The successor reconciles
committed results before processing remaining inputs in order. A retired
stream cannot create new effects.

Have two players use the same sequence and action. Drop the active host
before commit, after commit before confirmation and after [Lightyear cleans
up an unmatched spawn](../../engine/lightyear/crates/replication/replication/src/prespawn.rs#L120).
Delay one confirmation beyond the local cleanup window and deliver duplicate
inputs through the successor. Compare each player’s result with a no-loss
trace. Match or recreate the confirmed object once, retire denied previews
and suppress duplicate cues even when the preview is gone. Check the next
fresh input, both confirmed worlds and a late observer. A pause can qualify
for crash recovery only.

**Yard replication evidence (PERF-01, PERF-04).**

For the [yard trial](acceptance.md#performance-method), correlate each
builder’s inputs and completed edits with the server’s per-step body IDs,
activation changes, cross-builder joint graph and every recipient’s visible
set. Compare pacing, masks, quantization, baseline reuse and shared encoding
for identical audiences at equal visible fidelity. Record bytes by traffic
class and peer, loss, confirmed-state age in ticks, corrections, displayed
motion gaps and input-to-result latency. Predeclare fidelity limits. Delay
one recipient as a separate negative control. Detect the degraded view even
when server timing and body counts pass. Missing participants, concealed
bodies or incomplete work invalidate the workload. Report server timing
and client fidelity separately and repeat at the declared supported load.

Apply [fair-play requirements](core.md#fair-play) separately. The server validates all shared outcomes under the current rules regardless of any detection result.

## Character navigation

**Selected stack.** Use [Landmass and Rerecast](libraries.md#character-navigation-integrations) behind one creator contract for both 2D and multi-level 3D walkable surfaces. An actor on the bridge and an actor directly below it must remain on distinct routes. Record separate 2D and 3D outcomes. Flying or swimming freely through a volume would require a separate trial.

Use `bevy_landmass` for agents, routes and avoidance in both dimensions. Supply a planar mesh from the 2D level geometry. In 3D, use `bevy_rerecast` to generate walkable surfaces from approved Bevy meshes and adapted Rapier geometry, then `landmass_rerecast` to publish those meshes to Landmass. Check scale, axes, collision filters, agent clearance, transforms and cell revisions against the shapes the server actually simulates. Reject stale results after geometry changes. A 3D bake cannot stand in for the 2D input.

Separate four operations in the trusted platform. Build walkable data from approved geometry and collision snapshots. Find a route across connected regions and authorized links. Steer around temporary obstacles and other agents. Finally, pass desired movement to the [pinned Rapier controller](../../engine/rapier/bindings/bevy_rapier/src/control/character_controller.rs) and feed actual displacement back to the agent. Keep one movement owner. Experience code chooses intent and reacts to a blocked or canceled route.

[Rapier's character controller documentation](https://rapier.rs/docs/user_guides/bevy_plugin/character_controller/) describes collision-aware movement, sliding, steps and slopes. The review found no official Rapier recommendation for a particular route planner. Independent Bevy usage offers comparisons. The [Exofactory developer's implementation notes](https://exofactory.net/blog/2026-07-05/) describe Landmass and Rerecast integrated with shared movement using Avian. The [Awesome Bevy community catalog](https://github.com/nolantait/awesome-bevy) lists navigation options. These examples establish neither a community consensus nor compatibility with Rapier.

| Integration | Role | Remaining proof |
| --- | --- | --- |
| [Landmass](https://github.com/andriyDev/landmass) and [Rerecast](https://github.com/janhohenheim/rerecast) | Selected for 2D and 3D agents, route following, avoidance, movable navigation regions and [explicit traversal links](https://docs.rs/bevy_landmass/latest/bevy_landmass/struct.AnimationLink.html). Use Rerecast for 3D walkable geometry. | Supply 2D mesh input separately. Test Bevy meshes and the Rapier geometry adapter for the 3D bake. Do not add an Avian simulation to obtain geometry. Verify moving elements, region changes and streaming. |
| [Vleue Navigator](https://github.com/vleue/vleue_navigator) and [Polyanya](https://github.com/vleue/polyanya) | Reference only if a gap arises in planar maps, updated obstacles, overlapping layers, direction restrictions and route costs. | Demonstrate real floor transitions, changing traversal permissions and local agent avoidance. Verify a closed door or removed floor invalidates affected paths without blocking unrelated agents. |
| [Recast and Detour](https://github.com/recastnavigation/recastnavigation) | Native comparison for [tile updates](https://recastnav.com/classdtTileCache.html), [off-mesh connections](https://recastnav.com/structdtNavMeshCreateParams.html) and crowd behavior when Rust routes leave a demonstrated gap. | Measure C++ maintenance and integration, 2D fit, query cost, updates across cell seams and consistent agent behavior through the same contract. |

Keep [Oxidized Navigation](https://github.com/TheGrimsey/oxidized_navigation) as a historical Rapier integration reference. Its maintainer marks it deprecated and directs new work to Rerecast. Use this finding when revisiting older tiled-navigation proposals.

**Version fit.** The current [lockfile](../../Cargo.lock) identifies the local Bevy `0.20.1+wreckshop`, Bevy Rapier `0.37.0` and Rapier `0.36.1`. Upstream Bevy 0.20 plugin lines identified for qualification are [bevy_landmass 0.13](https://docs.rs/crate/bevy_landmass/latest), [landmass_rerecast 0.4](https://docs.rs/crate/landmass_rerecast/latest), and [bevy_rerecast 0.6.1](https://docs.rs/crate/bevy_rerecast/latest). None is in the current lock. Verify exact versions, Bevy crate redirects, asset and mesh types, gizmos, math representations and headless dependencies against our patched checkout. Upstream version ranges alone cannot close that check.

**Qualification scenes.** Keep the comparison projects outside the selected runtime.

1. Run a 2D maze with a narrow corridor, moving blockers, opposing crowds, unreachable goals and different agent radii. Check arrival, refusal, partial paths, cancellation and recovery from no progress.
2. Put a street below a bridge and connect floors by stairs, ramps, one-way drops, ladders and a lift. Check correct floor selection, allowable transitions, headroom, slopes and path continuity as cells unload. Fail any route that jumps between disconnected surfaces.
3. Close a door, move a platform and edit a construction while agents navigate. Separate temporary avoidance from durable obstacle and mesh changes. Check tile versions, stale replies, bounded replans and the result of actual collision-limited movement.

4. Drive a bounded behavior tree from the experience's Wasm logic using public sensing and navigation operations. Track work per agent and batch in the platform. Remove the target during a query, observe one cancellation and one task exit, ignore a late result and restore only declared state. Compare a save and resume with a continuous run.
5. Compare generation time, query and replan tails, memory, tick impact, peak moving agents and invalid routes in the same headless worlds. Begin on Windows, then Linux CPU. Keep debug visualizations and editor interactions as separate graphical checks. Record issues against the selected plugins and isolate any gap before comparing alternatives.
