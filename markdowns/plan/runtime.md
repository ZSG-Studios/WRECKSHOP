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
| Native Rust editor | Run one Bevy application for the window, Bevy UI with Feathers, input and scene viewport. Own project transactions and authoring guest lifetimes. Start gameplay through the standard platform loader. |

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
editor, CLI and authoring guest views of one capture. Show unavailable and
dropped measurements. Repeat with capture off and require identical game
state and event counts.

## Before the first session

Follow [stage 0](delivery.md#first-run-and-parallel-work). Use the
[N0-REG inventory](results/N0-REG.md) and update the affected checks when
workspace members, the loader or fixtures change. Record R0 consumers and
run three independent controls before live movement. The role builds and
their server graph check come before [LIVE-01](delivery.md#stage-1-handoffs).

1. **0A.** Use only the Bevy world, transforms, scheduling and task support
   needed for the hierarchy below. The [world package](../../game/shared/world/Cargo.toml)
   is `wreckshop-world`, with direct `default-features = false`
   dependencies on only the Bevy app, ECS, transform and task crates. Build
   and test it alone with `-p wreckshop-world`, since a workspace build
   merges features. Record runs under `game/platform/world` and expose the
   check through Xmake. Verify the dependency graph and loaded modules. Use
   no content loader, package, addon framework, SDK, worker process,
   database, window, GPU or renderer. Keep the snapshot in memory.
2. **0B-REF, Rust subset.** Start after the [`wreck_` prefix change](#keep-the-existing-movement-abi).
   Check exact [movement v2 bytes](#keep-the-existing-movement-abi),
   all eight scalar masks, bounds, rejected input and a subsequent valid
   exchange in the isolated worker. Hidden-field replies, replay and stale
   generations need the host validator in the [live worker exchange](#live-worker-exchange)
   and close in stage 1. A v2 guest accepts any nonzero generation, so a
   guest-only run cannot prove staleness. The full language and worker
   matrix closes later.
3. **CORE-00, guest-free control.** Run a windowless start, session lifecycle
   and clean exit in a separate application, with zero guest instances or
   package callbacks and no Sandbox files. Preserve offline `--catalog`.
   Use `experiences/blank/` with `game_mode = "none"` and no addons. That
   value means no mode and never selects a default. Record runs under
   `experiences/blank/startup` and expose the check through Xmake. Addons &
   Experiences leads and supplies the fixture. Shared generalizes experience
   selection and Server supplies the session states. As negative controls,
   request an unknown experience and a copy that names a missing addon. Each
   must name the missing input, start no session and select nothing else.
   Menu, camera and loading movement belong to LIVE-01.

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

**Role split.** [Startup](../../game/main.rs) requires exactly one compiled
role. [Shared networking](../../game/shared/networking/mod.rs) installs
that role's Lightyear plugins and registers the common protocol. Keep offline
catalog inspection available. Verify the [headless server](#role-builds)
through its dependency graph and actual startup without initializing a window,
graphics or audio. Check protocol and package agreement, input, replication and
ownership with two clients. Apply the same server rules offline.

### Role builds

Choosing a role at startup removes no dependency. Default Bevy includes
rendering, windowing and audio, and both Rapier bindings enable
`bevy_render` by default. Separate the roles in Cargo.

- **Manifest, Engine.** Keep one `wreckshop` package with `client` (default)
  and `server` features. Build each role separately and publish each to
  [its own location](audit.md#role-builds). Reuse compatible Cargo
  intermediates. Turn off workspace defaults for Bevy and both Rapier bindings and
  name each role's features. Bevy's `default_platform` collection includes
  `bevy_winit`, so the server lists individual features instead.
- **Protocol.** Lightyear registers prediction and interpolation markers as
  part of the shared protocol. Keep every feature that changes registration
  identical in both roles and register the protocol once in shared code, in
  the same order. Compare the protocol hashes of the two builds. A
  deliberately mismatched build must be refused with a reason before it
  joins, without stopping the host or an unrelated client.
- **Graph check, Server.** Resolve the server build alone and fail on
  any crate on the [forbidden list](audit.md#role-builds).
  Allow named type-only crates such as `bevy_camera`, `bevy_light`,
  `bevy_window` and `wgpu-types` when a selected library needs them. Record
  the library that brings in each one. Run the check against the client
  build as a negative control, which must fail and name the crates. Then
  start the dedicated server and its worker on Windows. Verify that the server
  initializes no window, graphics or audio. Check gameplay and clean shutdown.

The graph and real headless startup precede LIVE-01. N4 repeats them on the
installed artifact. Windows release qualification also requires a separate
session with no display or audio device available. Keep that environment
unverified until tested ([D-30](decisions.md)).

**Time integration.** Set Bevy fixed time, Lightyear and Rapier from one 60 Hz configuration. Strict tick accounting binds the authority. [Clients follow it](#time-and-collision-checks) and may slew or resynchronize. Use Rapier's [fixed schedule hook](../../engine/rapier/bindings/bevy_rapier/src/plugin/plugin.rs) and an explicit fixed timestep. Check phase order against Lightyear's receive, tick and send schedules. Count exactly one live Rapier step **per active authoritative space per committed tick**. Use separate counters for 2D, 3D, preview and prediction. Trace a render stall, two presentation-only frames, catch-up ticks and pause. Do not drop outstanding tick debt. Start movement in 3D. For full R4 repeat restore and correction checks in both dimensions.

Choose the role from the built product and typed launch arguments before opening
content. Adjacent files, project settings and packages cannot change the role,
policy or install roots.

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

Publish stable views. Defer notifications, bound notification chains and keep
actor, package lineage and generation through jobs and timers.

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

**One tick driver.** Server owns the driver for every authoritative session,
including solo and listen play. The pinned defaults cannot pass the stall
test. Lightyear converts 1/60 through `f32` to a step of 16,666,668 ns, so one
second yields 59 steps, and [Bevy's loop](../../engine/bevy/crates/bevy_time/src/fixed.rs#L243)
adds the clamped virtual delta.

1. Read elapsed monotonic time once per app update. Accumulate it as an exact
   count of nanoseconds × 60. Each 1,000,000,000 units owes one tick.
2. Keep the remainder and all unserved ticks in the driver. Bound the ticks
   served in one update so receive, send and diagnostics still run. Start
   with a proposed limit of four and measure it. Unserved ticks stay owed.
3. Let Bevy's existing loop run `FixedMain` exactly once per served tick.
   Set its overstep for the update instead of also adding the virtual delta.
   Leave the fractional remainder as the overstep that Lightyear reads.
   Never run a second fixed loop beside it.
4. Count driver ticks, Lightyear ticks and Rapier steps independently and
   stop the run on the first disagreement.

Test 60 ticks from one second, 3,600 from a minute at irregular frame
intervals and the injected stall. Use the unmodified defaults as the negative
control. They must miss the sixtieth tick.

**Client clock.** The pinned [Lightyear synchronization](../../engine/lightyear/crates/core/sync/src/timeline/sync.rs#L326)
paces client virtual time and can shift its tick by whole steps. Keep that
behavior. A client owes the authority no ticks and never steps authoritative
physics. Record each speed change and shift with its size and reason. Compare
clients with the authority by confirmed tick, never by local tick count.
Force one shift and verify no input is applied twice, no cue repeats and the
next confirmed state matches.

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

**Input time and presentation.** Stamp each responsive input with its client
capture time and [target tick](#input-admission). Use capture time to measure
latency only. It never gives an input priority. Clients interpolate between
confirmed snapshots and show the delay used. Show outstanding tick debt in
diagnostics. Keep editor, game and prediction clocks separate.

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

## Live worker exchange

The [supervisor](../../game/runtime/supervisor.rs) starts a separate
[`wreckshop-worker`](../../game/runtime/addon-worker/src/main.rs) in live mode.
Shared owns the messages and their vectors, Engine the process and Daybreak
the design review. The [movement v2 record](#keep-the-existing-movement-abi)
travels unchanged as a payload. Host and worker ship together, so this
private protocol makes no compatibility promise to creators.

**Channel.** Use `--live` for sessions. Keep the default stdin validation and
`--check-addon` modes working. The host starts the worker and owns private
stdin and stdout pipes. Send bounded diagnostics on stderr. No listening
socket, shared memory or inherited handle beyond those pipes. Dedicated host
threads read and write the pipes. A full or silent pipe can cost the
simulation thread no more than the tick's reply budget.

**Frames.** Prefix each frame with its little-endian 32-bit length and check
it against the limit for that message before allocating. The [live framing
limits](../../game/runtime/bindings/live.rs) allow 64 KiB for control and
exchange frames, including the envelope. Send modules in chunks
within the existing 64 MiB module limit. An unknown type, wrong length, wrong phase or trailing
byte is a protocol fault and ends that worker.

| Message | Direction | Content |
| --- | --- | --- |
| Hello, Ready | Both | Exact protocol version, build identity and a fresh worker incarnation chosen by the host. A mismatch refuses startup. |
| Load, Loaded | Host, worker | Instance ID, module digest and length, guest profile, limits and bounded chunks. The worker recomputes the digest. Loaded means validated, instantiated and initialized. |
| Exchange, Reply | Host, worker | Envelope plus one ABI record. The worker copies the envelope back without interpreting it. |
| Fault | Worker | Instance ID, request ID if any and a bounded reason such as trap, exhausted fuel or refused module. |
| Unload, Shutdown | Host | Retire one instance or drain and exit by a deadline. |

The envelope holds the incarnation, instance ID, owner, generation, request
ID, session and tick. The host remembers what it sent. A reply is a match
only if every envelope field and the v2 owner, generation and sequence agree
with the one outstanding request. Keep one exchange outstanding per instance.

**Tick.** Prepare sends the request for tick N. Decide waits for its reply
within a bounded budget shared by all instances for that tick, then commits
accepted results in N. Start with a proposed 2 ms and set the measured value
under [PERF-02](acceptance.md#performance-method). The wait counts as critical
work. During catch-up each served tick has its own exchange and budget.

- **Reply in time.** Validate the whole record, then recheck current grants,
  ownership and target generation. Check that hidden fields are zero, the
  direction equals the granted intent and counters advance by the allowed
  amount. Reject any mismatch without changing the world or counters.
  Validate the host's own copy of the reply and take host-owned fields from
  the host's record.
- **Missed reply.** Close the request as expired. The guest causes no effect
  in N and the simulation continues. Never apply the reply later or carry the
  previous decision forward. Use a new sequence for the next request. Offer
  an unacknowledged contact begin again until one accepted reply counts it.
- **Replay.** Record the outcome of each request, including expiry. Replay
  uses the record and never repeats the wait.

**Overdue work.** Interrupt a running guest by wall-clock deadline as well as
fuel, using [Wasmtime's epoch interruption](../../engine/wasmtime/crates/wasmtime/src/config.rs#L814).
Bound each call and tick, never the total lifetime of a healthy server.
A trapped or interrupted instance is discarded with its whole uncommitted
batch, including any valid earlier commands. If the worker itself stops
answering, the host terminates it. Propose 30 consecutive misses as the limit.
That worker's instances are lost together. Other workers and host work keep
running.

**Restart.** Start a new process with a new incarnation, reload verified
modules and raise every owner generation. Take state from the last commit,
never from the old worker. Ignore frames from an earlier incarnation. Propose
three restarts in 60 seconds, with increasing delay. After that disable the
affected addons, show the reason to players and the operator and require an
explicit retry. Never run the guest inside the host.

**Checks.** Compare both sides with independently written byte vectors.
Split and join frames at every byte. Send an oversized length, unknown type,
early Exchange, wrong digest and duplicate reply. Stall the guest, fill each
pipe, end the worker mid-frame and return a reply after its tick. In every
case the host completes its owed ticks, reports one reason and accepts the
next valid request. A delayed reply that would have been valid in time is the
negative control for expiry. ISO-01 separately proves containment.

## First playable session

Networking leads LIVE-01 on Windows x64 only for Stage 1 ([D-25](decisions.md)), after the [three controls](#before-the-first-session). Follow the [stage 1 handoffs](delivery.md#stage-1-handoffs) for owners and order.
Run one authoritative 60 Hz headless host, one supervised server worker and
two separate graphical clients. Keep the [catalog](../../game/runtime/addon-host/mod.rs)
and [worker checks](../wasm.md) usable. This first session supplies partial
N2, R4 and PLAY-02 evidence.

1. **Prepare.** Build `movement-rust@0.1.0`, capture its exact module identity and resolve [movement](../../experiences/movement). Select it with the same platform binaries that run the blank experience and verify the requested Rust module and profiles. Exercise the menu and camera first in the blank experience, then in movement. Start each role as described in [starting and joining](#starting-and-joining). Start a headless host, an isolated worker and graphical client A. Reserve a separate fresh process for B. Record role, platform, source, profile, module, protocol and tick rate. Each client shows a camera, floor, visible object, ownership and connection state.
2. **Bind.** Run the [Rust movement fixture](../../addons/rust/movement/shared/src/addon.rs) in the server worker. Both [client](../../experiences/movement/client/profile.toml) and [server](../../experiences/movement/server/profile.toml) profiles select it. The first proof requires live server execution. Show replicated results in both clients and report client guest execution separately as pending until tested. Any client instance has independent state and presentation rights only.
3. **Move.** As a first implementation, use a position-controlled kinematic object with a collider on a marked X lane and a fixed sensor. A requests control and moves right. The host applies a small fixed displacement only from an accepted guest reply. After A enters and leaves the sensor, stop the object and launch B with no session history. Check its first baseline against the host’s position, ownership, revision and hit count at the covered tick. No earlier cue plays. Release A’s control and let B drive the same object through a second entry. Report each acknowledged begin once.
4. **Compete.** Send conflicting requests from A and B for one [target tick](#input-admission). Resolve the winner by the [transaction order](#public-gameplay-contracts). The loser receives a reason. Repeat with swapped roles, repeated input and a disconnect while holding control. Require one owner and one movement per accepted input.
5. **Observe.** Compare authoritative and last-confirmed positions in integer millimetres at the same tick after delivery, independently of interpolation. Match ownership, revision and contact counters. Keep a short trace tying input, guest output, committed effect and each client observation together. Use host-side tick and request IDs. Test guest profiling spans and counters later through the SDK.
6. **Disprove a bypass.** Repeat the same input with the addon disabled and then with movement denied. No input-driven displacement is allowed. Keep movement enabled for the per-player visibility cases. Compare A and B separately. Exercise addon read denial in separate cases and observe zeroed withheld fields. Restoring the grant must permit movement again. Drive each case from the [session policy](#session-policy-for-the-test), with no test-only bypass.
7. **Recover.** Test denial, stale handles, atomic host rejection, bad replies and worker loss below. Keep unrelated host work running. Disconnect B, move the object with A and reconnect B. Deliver the current baseline without replaying old contacts. Add a third late observer for construction. Repeat with a clean leave and with a killed client that rejoins at once. Run both normal and disrupted gameplay schedules in Stage 1 and verify simulator readiness separately. Exercise actual transport loss, jitter, duplication and reordering for full R4. The pinned [link conditioner](../../engine/lightyear/crates/io/link/src/conditioner.rs#L85) offers no duplication, so use the seeded UDP impairment proxy from [R4](acceptance.md#native-and-guest-foundation), owned by Testing & Validation.
8. **Qualify.** Report first divergence, pending work and a verdict per participant. Defer Linux setup, CPU, worker, headless, graphics and cross-platform sessions to launch qualification. Keep loopback, two-machine LAN, cross-play and physical GPU evidence separate. Full R4 requires the declared supported load. Record the [three performance verdicts](acceptance.md#performance-method) from this milestone, including unavailable stretch workloads. Take timing from the recorder named in the [stage 1 handoffs](delivery.md#stage-1-handoffs) and declare its limits before the run.

**Contact setup.** The pinned [Rapier defaults](../../engine/rapier/bindings/bevy_rapier/src/geometry/collider.rs) omit kinematic versus fixed collisions. Include `ActiveCollisionTypes::KINEMATIC_STATIC` for this pair and enable `ActiveEvents::COLLISION_EVENTS` on the sensor. Check both entry and exit events. Hold the body inside for several ticks and verify only one hit. Repeat with that pair disabled as a negative control. On restore, establish existing overlaps before delivering new entry events.

**Contact messages.** The pinned [Rapier plugin](../../engine/rapier/bindings/bevy_rapier/src/plugin/plugin.rs#L354)
inserts its collision, contact force and mass message buffers directly. Source
inspection found no registration for Bevy's message cleanup, so those buffers
would grow for the life of a server. Confirm this in a small headless run
first. In the platform physics module, register each buffer once per dimension.
Leave the vendored plugin unchanged. Read contacts by cursor in Finish, before
cleanup. Cross the sensor 10,000 times, including several ticks in one update.
Require every begin and end exactly once and a buffer that returns to its
starting size. Run without registration as the negative control.

### Starting and joining

- **Commands.** The server build takes an experience and a bind address. The
  client build takes an experience, a server address and a development
  connection file. Expose both through Xmake. Reject an unknown or incomplete
  argument with usage text and a failing exit. Never open a default game
  instead. `--catalog` stays offline in both builds.
- **Development connection.** The pinned Netcode defaults use protocol ID 0
  and an all-zero key. Refuse to start a server with either. For LIVE-01 the
  launcher creates a fresh key for the server and one short-lived connect
  token per client under ignored run state. A client never receives the key.
  Pass secrets by file, never by command line or log. Restrict key and token
  files to the current user and delete them when the run ends. Bind to loopback unless
  the operator names a LAN address. Exclude this profile from exports.
  Daybreak reviews it before use.
- **Identity.** Give every connection attempt a fresh connection ID. Keep the
  stable player ID separate. The server maps one to the other from admitted
  credentials and never from a value in a game message. The pinned Netcode
  server rejects a connection ID that is still connected and otherwise waits
  for its timeout, so reusing the ID would block a crashed player.
- **Rejoin.** When an admitted player returns while the old connection is
  still open, retire the old generation, release its control, seat and
  leases, keep the player ID, then send the new baseline. Test a clean leave, a killed client that returns
  inside the timeout, one that returns after it and two live clients
  presenting the same player. One generation controls the player at any time.
  A different player with the same requested name replaces nobody.

### Session policy for the test

Distinguish the audience of a result from what the movement addon can read
([D-29](decisions.md)). The session explicitly identifies the affected player.
When X is hidden from B, B receives zero and A sees the true position.
When contact is hidden from B, B receives zero contacts and no cue. A sees
one cue for the acknowledged contact. A separate addon denial case cannot
generate an acknowledgement from a contact the addon never received.

The server owns one session policy. Resolve it through the
[package rules](packages.md#resolution-and-permissions). The effective grant
is what the package requests and the policy allows. Map it to v2 as bit 0 for
movement, bit 1 for reading X and bit 2 for contact. Missing means denied.
Reject an unknown key or value by name before the session starts. A disabled
addon has no instance.

An authorized host operation can change the policy during the run. A
removal applies as soon as the host accepts it, before the next commit. An
addition applies at the next Collect. Both raise the policy revision. A
request prepared under the old revision cannot use a removed grant.
Test a misspelled grant, a missing one, revocation between Prepare and Decide,
and restoration. Daybreak reviews this path.

### Keep the existing movement ABI

The [C header](../../sdk/abi/abi.h) describes two 48-byte records, each twelve little-endian 32-bit words in a 64-byte private exchange region. Keep these v2 records and their behavior for all nine fixtures. The [Rust bridge](../../addons/rust/movement/shared/src/bridge.rs) expects nonzero owner, generation and sequence, an X coordinate from −9000 to 9000 mm, direction −1, 0 or 1 and a begin-contact bit. Keep reserved words zero and counters within range, as the header states: `hits` never exceeds `steps`, and a request's `steps` stays below 4294967295 so the next count fits.

The header also states three refusal rules. A guest refuses a request whose `caps` has any bit outside `WRECK_ALL` (7). It refuses a nonzero input outside its grant: `dx` needs `WRECK_MOVE`, `x_mm` needs `WRECK_READ_X` and `contact` needs `WRECK_CONTACT`. A refusal returns zero and leaves the 48-byte record unchanged. A guest without an interpreter also leaves the 16 bytes behind the record unchanged. The worker ends a guest whose refusal changes any of these bytes.

**Prefix.** The guests export `wreck_buffer` and `wreck_exchange`
([symbol names](abi.md#symbol-names)). [D-15](decisions.md) changed the prefix
only. The record bytes and meaning stay the same and no old alias remains.

The guest echoes direction, observed X and granted actions, advances a step counter and acknowledges contacts. It does not compute a world pose. The host maps a valid direction to a bounded lane step and owns collision response. For a reproducible first trace try 10 mm per tick at 60 Hz, stopping at the lane ends. Test the limits and both signs. Document the chosen stride in the fixture. Do not add fields to v2 to carry session, tick, target or multi-command data. Correlate them in the host exchange.

**Portable regression.** The [worker test](../../game/runtime/addon-worker/src/check/cases/cases/a1_each_mask_gets_its_own_reply.rs) exercises [all eight legal masks](../../game/runtime/addon-worker/src/check/cases.rs) and checks that a reply exposing a hidden position is rejected. For mask 5 the host grants movement and contact, hides a real position of 750 mm and sends zero in its place. The worker uses sequence 105 for mask 5. Keep sequence 11 for the separate EGP Technical §2 vector below. Offsets 24 and 28 are signed and the position and direction swap places in the reply.

```text
request  48  2  7  3  11  5   0  -1  1  4  1  0
reply    48  2  7  3  11  5  -1   0  5  2  1  0
```

Reject a reply containing the hidden position. Verify the sequence, counters and world are unchanged. Accept the corrected reply once and reject a replay. These reply cases belong to the stage 1 host validator. Preserve separate tests for valid scalar exchanges, host transaction groups and any future guest group protocol.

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
- Expand Sandbox to precision alignment, grid and angular snapping, collaborative ownership, blueprints, vehicles, seats, steering, motors and suspension. Paste a contraption twice with remapped IDs, rebind external references explicitly and delete one copy independently. Expose the vehicle camera through the same replaceable contract as seats, steering, motors and suspension. Entering a seat selects it, and leaving, disconnecting or losing the vehicle restores the previous eligible view. Race two drivers for the same seat and cross a cell boundary. Revoke control on voluntary exit or disconnect. Allow immediate takeover by an eligible driver without consuming any stale input from the previous one.
- Bound the lifetime and count of visual debris and proxies. Qualify compact static building blocks, dirty-region collision and replication, streamed cells, support and damage, bounded collapse and resumed destruction separately. Keep gameplay fragments authoritative. Test these workloads independently from the dynamic yard.

Treat blueprints as data. Explain limits before a paste and reserve capacity for
removal and recovery.

## Creator API and networking

**Contracts.** Define named provider slots for movement, spawn, tools, HUD and round rules. A blank mode runs with a free camera and none of the Sandbox defaults. Support independently replaceable health, combat, inventory, camera, interaction, objectives, weather, teams and navigation behavior. Expose typed queries, read views, commands, events, cancellations and asynchronous receipts. Generate bindings, examples, diagnostics and documentation from a shared schema. Trial missing primitives with a second use case.

**Actions.** For operations open to addon modification, gather read-only decisions and permitted modifiers, recheck the combined proposal at commit and notify observers after success. Use ordinary Bevy systems for internal work. EGP's handler names and global dispatch conventions are optional. A late refusal leaves no partial change. A failed observer cannot reverse a committed action. Generate each check with one signature shared by samples, SDK calls and provider tests. A plain guest method never counts as a check. Exercise a real refusal through every generated check. Separate rights to use a contract on one's own object, attach it elsewhere, read and write fields, listen, send, check and modify. Return one result per batched ray or shape query in input order, including miss, invalid and unavailable. Break equal-distance ties by stable identity.

**Execution.** A linked library shares its consumer's rights and budget. A runtime service is a separate owner with typed requests, timeouts and versioned replies. Content-only packages need no code instance. Bound CPU, memory, events, requests and outstanding work by owner and realm. Share verified compiled code where possible, never mutable guest memory. Compare serial and parallel execution on the same input with deterministic commit order. Track deployment bytes separately from incremental live memory and runtime cost.

**Memory measurement.** For each language, run the same workload per owner at every active store count from 1 through 16. Touch private state and record steady and peak private commit across the host and all workers at each count. Report incremental bytes per store as `(steady bytes at 16 − steady bytes at 1) / 15`. Compare matching platforms and profiles. Record cold and warm conditions, mixed sessions, parked state and wake cost separately.

**Language scope.** Keep Rust, C, C++, Zig, Odin, C3 and AssemblyScript direct guests, C# on managed .NET 11 Mono WASI and Luau on its guest interpreter. Test every package independently. Qualify actual SDK behavior, cold and warm starts, park and wake, recovery and live instance scaling for each advertised language. A shared runtime download alone cannot prove a shared memory saving.

**Replication.** Default fields to local. Declare authority, recipients, precision, cadence, priority, history and prediction separately. Register these contracts through Lightyear and its Replicon backend. Provide a byte and history estimate. Give control and acknowledgements priority over bulk state, downloads and transient voice. A baseline includes visible cells, entities, constraints, ownership, active tools and animation. Bound deltas until acknowledgement. Discard obsolete views on relevance or role changes. Test idle clients, loss of history and resync.

**Prediction.** Start shared assemblies with server simulation and client interpolation. Add local movement and grab-target prediction after measuring corrections. Restore only the opted-in prediction world, including related joints, contacts and proxies, then replay unacknowledged inputs. Never rewind the live simulation. Query bounded historical shapes for adjudication on the server only. In every language, refuse that query from a predicted handler or client guest with no history returned. A predicted shot sends a request and may show a cue. Deduplicate predicted effects by identity. Delay irreversible rewards and saves until confirmation. Capture the first divergent tick across platforms without assuming bit-identical physics.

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

Reject contradictory modifier bounds. Limit replacement to exported slots and
run every shipping template unchanged.

Spatial sound, blending, weather and constraints are platform primitives
behind these contracts. Prove each in two independent games. Give every
interactive gameplay family an accessible path under UI-01, including names,
focus, captions or a visual equivalent for sound, and rebindable controls.

Attaching a weapon needs an attachment right on that player. Reading the
player's input and aim are two further rights. Using a contract on one's own
creature grants no read of its fields or of another target. Hide private tags
from interaction prompts and query results. Verify each denial separately.

**Reading a hinge angle** · [Proposed SDK calls in all nine languages](abi.md#reading-a-hinge-angle)

1. Give the Rust physics module sole ownership of the read through the Rapier bindings. Use the existing Bevy plugin or a thin adapter for any missing integration. Pure tool functions can run without a plugin.
2. In headless Bevy, rotate a known hinge and verify the signed angle in radians after physics writeback. Check that a removed hinge returns a stale-handle result.
3. Publish that read through the public Wasm C ABI. The loader resolves the opaque hinge handle and returns the approved snapshot value through the generated SDK. Test the same operation from a Sandbox gate and a puzzle bridge. Each guest chooses its threshold. Motor changes require a separate command. Leave [movement v2](#keep-the-existing-movement-abi) unchanged.

**Removal check.** Build without the optional hinge feature. Omit its systems, registrations and exclusive dependencies. Keep operation IDs reserved and omit the capability from discovery. Report the missing requirement before activating a dependent package. Optional callers receive `unavailable`. Run an unrelated experience unchanged and verify that removing Sandbox alone leaves the bridge working when the feature is enabled.

| Contract record | Fields and behavior |
| --- | --- |
| Published operation | Stable ID, version, receiver, side, legal phase, field types, units, precision, defaults, bounds, audience, ownership, cost, refusal reasons and deprecation status. Define round-trip behavior for unknown optional fields. |
| Invocation | Host binds caller, actor, role, world and instance generations, tick, operation and request IDs, target revision, authority term, lock, policy revision, expected providers, deadline and reservation. Do not take caller identity from a guest. |
| Handle | Opaque and scoped to owner, kind, realm, generation, phase and expiry. Revalidate for every callback and completion. Allocate provisional objects only in the pending edit. Publish handles once committed. Retire exhausted generations. |
| Completion | One authoritative terminal outcome with request ID, reason, charged work, commit and application ticks where applicable and optional permitted source span. Pending and caller wait expiry are nonterminal. Use the shared [outcome codes](abi.md#outcome-codes), including `busy` and `absent`. Withhold private details. |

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
   Luau, then the remaining five languages. Compare the same live read,
   accepted change, refusal and recovery. Extend coverage as services land.
2. For each public SDK operation run [self-testing Wasm packages](sdk-tests.md#two-independent-verdicts)
   in all nine languages and applicable contexts. Compare internal
   assertions with independent observations of Bevy state, peers, durable
   effects or device output. Check both against separately authored results.
   A false pass with no effect must fail externally. Report a pre-start
   refusal by its diagnostic, zero starts and zero effects. Exercise editor
   operations in the authoring host and verify their absence in gameplay.
3. Separately record all 99 language and [exercise](acceptance.md#creator-exercises)
   pairs. Include an initial scene, rights, providers, trace, expected
   events, a denied variation and a guide. Test as a game and independent
   addon where applicable. Repeat in preview, standalone and networked play.
   Verify the installed SDK under TOOL-01, CREATOR-01 and CREATOR-02, then R5.
   Test unchanged guest packages on mobile clients at their release gates.

Track actual prior-minor binaries under COMPAT-01 when available and the
promised range under V1-01. Keep [service cases](#world-services) and mixed-language composition distinct
from binding coverage.

## Guest lifecycle and conformance

Daybreak owns the isolation, admission, permission and failure-containment design and review. Require equivalent protections on each client and server platform. A path stays blocked while those guarantees remain unverified. Keep creator-asset processing and speech separate from guest execution.

**Worker containment (ISO-01).** Wasm limits alone are insufficient. Apply
operating system restrictions to guest, asset and compiler workers on every
platform. Give a worker no ambient file, network, process or device access
and only the handles its host passes. A compiler or importer receives named
inputs and one output folder. Limit process memory, CPU time and child
processes from outside the worker. Require more than one independent barrier.
Engine builds this. Daybreak designs and reviews it. Probe each restriction
from inside the worker, with an unrestricted control that shows the probe
works. If a restriction cannot be applied, refuse to start the worker and
name it. ISO-01 passes separately per platform before any third-party content
is admitted. First-party fixtures in earlier stages earn no isolation pass.

1. **Prepare.** Match exact guest module, optional payload, approved runtime, ABI and toolchain. Require only declared imports and explicit initialization. Verify independently built packages without developer SDKs installed. Recreate workers from verified inputs. Initial compiled code reuse is private to an eligible process. Refuse compiled native code supplied by a publisher. Require a separate review before enabling a persistent compiled-code cache.
2. **Run.** Separate owner stores, grants, memory, clocks, random state and failure accounting. Bound compilation, messages, resident data, compute, requested native work, expansion, network and GPU use per owner and in aggregate. Track active work and deadlines independently of fuel. Request cancellation of overdue work and reconcile pending commits. Multiple independent owners must keep making progress.
3. **Recover.** Discard incomplete guest proposals and expire their incarnation. Reconcile unresolved durable requests. Reconstruct from declared records. Keep required guards unavailable until restored. Repeated failure returns the user to a safe menu or the operator to maintenance. Do not substitute in-process gameplay. Rebuild guest caches from authoritative state in a fresh instance. Only preview may reload a validated dependency group in place.
4. **Measure.** Replay all eight scalar masks and boundary cases, then compare any separate grouped protocol at widths 1, 4 and 16. For pure transitions trial sixteen logical owners with two live stores and at most one cold wake per frame. Renew generations on wake. Stateful interpreters, closures and managed heaps stay resident until a distinct state migration proves equivalent behavior.
5. **Demonstrate.** Keep one reproducible nine-language 3D scene with declared owner and body counts. Compare interactive, headless, finite and GPU results from the same inputs. Include reset, contact, skips and four distinct views of behavior, startup, timing and live memory. Record missing counters. Preserve the original seven- and eight-owner counts only as separate comparisons.

### Managed guest checks

The [current worker](../../game/runtime/addon-worker/src/check.rs) and [managed reactor](../../sdk/runtimes/dotnet/reactor.c) define a development fixture. Keep its version 1 bundle checks, private assemblies, expected entry and framework inventory separate from production admission. An image prefix cannot establish that an assembly is admissible. Require a separately verified matching runtime, package contents and feature receipt. The bundle tag is `WRKD`. Compare the full untrimmed .NET 11 or newer guest with deferred loading only when the same libraries and behavior remain available.

The current worker expects the complete `0xffff` diagnostic mask. EGP's `0xefff` alternative treated compression as optional. Preserve the stricter current fixture. Report collections, LINQ, events, exceptions, reflection, async, JSON, UTF-8 streams, regular expressions, numerics, date arithmetic, GC survivors and compression separately. Record the three denied ambient-access cases independently of positive library features. Test project references, generics, virtual dispatch, delegates, surviving objects across collection and two owners with independent counters. A failing peer cannot disturb the other. Measure first-use, warm and private memory costs again after each runtime change.

Use the [regression cases](#lessons-carried-from-egp-wasm) and the EGP values below as comparison controls. The last column is what WRECKSHOP enforces now. No value here is a budget or proves production eligibility.

| Quantity | EGP comparison value | Enforced by WRECKSHOP |
| --- | --- | --- |
| Direct guest memory | One 64 KiB page for movement, two for full C++ | One 64 KiB page for every direct guest |
| Interpreter memory | 4 MiB per store with a 2 MiB Luau allocator | 4 MiB per store |
| Interpreter payload | Not recorded | 16 KiB |
| C# memory and payload | 64 MiB linear memory bound and a 4 MiB bundle of 1 to 32 assemblies | 64 MiB per store and a 4 MiB payload |
| Module file | 40 MiB for C#, 16 MiB for the rest | 64 MiB for every guest |
| Tables | One of 65,536 elements | Two of 65,536 elements |
| Each setup call | 100 million fuel and 100 epochs. C# startup uses 300 million fuel. | 20 million fuel and 100 epochs. C# uses 300 million fuel and 1,000 epochs. |
| First exchange | 100 million fuel and 100 epochs | 100 million fuel and 100 epochs in the development check, 100,000 fuel and 10 epochs in live play. |
| Later exchanges | 100,000 fuel and ten epochs | 100,000 fuel. 100 epochs in the development check, 10 in live play. |
| Worker process | Not recorded | 512 MiB of committed memory and one process, on Windows live play only |

These are limits, not measured use. The 512 MiB cap is a chosen value. C# has no 2 MiB requirement or target ([D-14](decisions.md)). Measure and report its real memory use.

An epoch is nominally 10 ms, and Windows may stretch it to about 16 ms. In
live play the Host sends the fuel and epochs that bound every exchange,
including the first. The Host refuses to start a worker if
twice the nominal deadline reaches its 500 ms silence limit. The development
check keeps longer deadlines, so a busy machine does not fail a healthy call.
Only direct guests run in live play. The final gameplay limits are set at
LIVE-01.

Wasm GC is off, so a guest has no second heap for GC types. Exceptions stay on
for Luau. Wasmtime keeps their objects in a heap outside linear memory, which
the store limit bounds separately, so a guest can hold up to one more memory
limit there. This is a known limit.

### Lessons carried from EGP-Wasm

EGP-Wasm solved these problems in a C++ test host. It is the behavior
reference for WRECKSHOP's guest runtime. Its code may be the starting point.
Rewrite or refactor it into idiomatic Rust against the pinned Wasmtime API,
with Rust ownership, types and errors. A line-by-line translation is not
enough. Departing from a lesson needs a written reason
and a passing check of equal strength. Nothing here depends on the local
reference folder being present.

**Language rule.** Write the platform, host, worker and their tests in Rust.
C and C++ remain only as creator languages, inside the Mono and Luau
interpreters, in the smallest shim their APIs require and in
[confirmed native libraries](libraries.md#selection-order).

| Area | Keep this behavior |
| --- | --- |
| Ownership | Give every owner a private store. Share only immutable compiled code and verified payload bytes. Release the raw module bytes once compiled if nothing else needs them. Reset replaces the store and keeps the compiled code. |
| Admission | Check the module's imports, export signatures and declared memory before use. Direct guests import nothing and declare exactly their fixed memory. Interpreters get a named import list with exact signatures. Refuse shared or 64-bit memory. Guests own no threads. |
| Ambient access | Supply no files, network, environment, arguments, real clock or entropy. Fixture time advances by a fixed step. Process exit traps. |
| Two limits per call | Use fuel for work and a separate epoch deadline for elapsed time. Set both before every call, including buffer and setup calls. Startup and diagnostic allowances never raise the gameplay allowance. |
| Exchange | Mask ungranted input to zero before the guest sees it. Reread the buffer after the call because memory can move. Require the exact length and check every reply field against host state before committing. |
| Rejection | A guest that declines leaves the request bytes, the output and all counters unchanged. If it altered the buffer, trapped or returned a bad length, discard that store. |
| Groups | Validate and stage every record before committing any. One bad final record or duplicate owner rejects the whole group. |
| Generations | Every wake or rebind gets a higher generation. Refuse foreign, stale and replayed checkpoints. At the last generation keep the live guest and refuse to park it. Never wrap a counter. |
| Parking | Park only guests whose full state the host holds. Closures and managed heaps are lost on close. Reject invalid input before evicting anyone. A failed wake still uses that frame's one cold start. |
| Workers | Allow one queued or running job per owner. Reject duplicates and a full queue at once. Only the simulation thread changes the world. On shutdown cancel queued jobs, finish running ones, join, then close stores and finally the engine. |
| C# payload | Before the guest sees it, bound the bundle and check its header, sizes, zero padding, entry name, order and case-insensitive duplicates. Refuse framework names, native code and trailing bytes. |
| C# runtime | Ship all 181 untrimmed framework assemblies. Load CoreLib at startup and the other 180 on demand. Pin the framework by hash and verify the finished image with a checker separate from the packer. |
| Memory reports | Keep logical, resident, private, compiled-code and disk sizes separate. Measure added cost per owner in fresh processes. A missing counter is unavailable, never zero. |
| Builds | Build from pinned local inputs into a new stage and publish only after checks pass. Never replace a file that a running process has loaded. |

**Regression cases.** Keep two healthy peers alive through each fault and
require both to progress afterward. Cover:

- All eight grant masks, each invalid request and reply field, replay,
  self-granted actions and the last counter value.
- Zero fuel, an expired deadline, refused memory growth and an interpreter
  allocation failure.
- Repeated park, wake, close and rebind across mixed languages.
- For C#, a forced collection, the full feature mask and 1,024 further warm
  exchanges with a quiet peer unchanged.
- For the worker queue, duplicates, capacity, drain, cancellation and join.

**Gaps in the current worker.** The [Rust check](../../game/runtime/addon-worker/src/check.rs)
covers the wire record, imports, fuel and store limits. It is a development
check and still needs:

| Gap | Close before |
| --- | --- |
| Epoch deadlines beside fuel | LIVE-01 |
| Exact memory declarations for interpreters and C#. Direct guests are already held to one page. | 0B-REF |
| Proof that a declined call left the request bytes unchanged | LIVE-01 |
| Faults and recovery with live peers. Today one guest runs alone. | LIVE-01 for Rust, 0B-REF for the rest |
| Host validation of the C# bundle and an independent check of the runtime image | 0B-REF |
| C# warm-exchange regression and the Luau allocation-failure case | 0B-REF |
| Compiled code reused across owners | 0B-LAB |

The Odin and C3 builds also set no explicit memory maximum. Prove each result
declares the required limit or set it.

**Inherited adapters.** The Mono and Luau files in `sdk/runtimes/`
and the .NET binding scripts closely match EGP-Wasm, and the Rust .NET packer
was rewritten from its packing scripts. Treat them as inherited
fixtures. R0 records a decision for each one: rewrite it in Rust after a
short trial, or keep a small C or C++ shim and name the interpreter API that
needs it. Shared owns the adapters and Tooling & Builds the packing.
Keep the old fixture until its replacement passes the same cases.

Old measurements were taken on one Windows machine with trusted fixtures.
They set no WRECKSHOP budget and prove no containment, Linux support or
result for Odin, C3 or AssemblyScript. Shaders stay on WESL.

## World services

| Service | Core behavior | Decisive check |
| --- | --- | --- |
| Identity and editing | Preserve persistent IDs and distinct slot, owner and epoch identity. Reserve resources and resolve all links before a multi-entity change. Track separate observation, save and per-peer change cursors. | Exhaust a small generation counter, interrupt a paste and remove during iteration. No old handle, half-joint or lost observer update. |
| Coordinates | Use x/y/z/w quaternions, column vectors and an explicit matrix layout. Convert assets once. Separate far-world coordinates from render-local offsets if precision trials require it. | Match a known transform, heading, normal, winding, depth and collision through cooker, Bevy, Rapier and SDKs. Refuse unsupported shear and scale. |
| Input and camera | Each client has one local player, with no split-screen ([D-17](decisions.md)). Map named actions and show current bindings in prompts. Route once through protected controls, modal, tool and world in that order. Choose first-person, third-person or temporary cameras per view by priority and stable tie. Pick against the last displayed view, projection and viewport. | Rebind, unplug, type, unpause or lose focus while dragging. Check press, hold, cancel and release. Test camera cuts, collision, resize, moving targets and a private object behind cover. The server rechecks intent. |
| Client lifecycle | Follow the [client lifecycle](#client-lifecycle) rules on focus loss, minimize, sleep and resume. | Repeat each transition under OPS-01 while holding an object, speaking and streaming audio. No stuck input, duplicate effect or silent capture. |
| Time | Persist timers by scoped ID, cause, version, target and simulation due time. Recheck authority at delivery. No persisted grant or closure. | Pause solo simulation with UI still responsive. A player's menu cannot pause a shared host. Respawn after five simulated seconds across a save and tick-rate change. |
| Animation and audio | Bevy owns clip state, masks, blending, attachments, playback and buses. Assign one root-motion writer. Server ticks own hit windows. Bound voices, decoding and buffers. | Interrupt blending, skip a rendered frame, test IK and ragdoll transitions, join late, change audio devices, mute a queued cue and unload its cell. |
| AI and environment | Native path queries, traversal links, spatial senses and state transitions feed authorized game tasks. Expose typed blackboards to behavior logic. Track tile versions, changed obstacles, radius, partial paths, replans and cancellation. | Lose a target during a path, cancel once, restore explicit state and display the reason. Different frame pacing leaves authoritative weather unchanged. |
| Cells and construction | Stage dependencies as a group. Distinguish loading, collision-ready, simulation-ready, visible, failed and retiring states. Keep cross-cell mechanisms under one authority. Bound asynchronous stream requests and keep dependencies resident while anything uses them. | Reverse at a boundary and cancel obsolete loads. Hold at the last safe position if collision, bindings or required navigation are missing. A camera alone cannot make an unloaded world active. Repeat with low memory, a map change and an undo that spans two cells. |

**Refused work.** Tell callers why new work is refused, and record every rate
change for replay.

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

### Client lifecycle

Client leads these desktop rules. [Mobile suspend](acceptance.md#mobile-client-parity)
has its own cases.

- **Lose focus.** Release held actions, pointer capture and an active drag
  once through their normal cancel path. Keep the session, receive and
  acknowledgements running. Apply the player's background audio setting.
  Push-to-talk ends. Continued open-microphone capture needs a visible
  indicator and the player's existing consent.
- **Minimize.** Also stop rendering frames. End microphone capture unless an
  indicator stays visible outside the window. Keep network and session updates
  running without relying on presentation callbacks. Bound queued
  presentation and drop obsolete frames, never confirmed events.
- **Sleep.** Stop microphone capture and release input before suspension when
  the system gives notice. Assume it may give none.
- **Resume as a client.** Treat elapsed sleep as lost time. Keep the
  connection if it is still valid, otherwise rejoin through ordinary
  admission. Take a fresh baseline and resynchronize the clock. Send no input
  captured before sleep and replay no old cue. Reopen audio devices. Never
  restart microphone capture without the player's action.
- **Resume as an authority.** Record sleep as an explicit pause, so it owes no
  ticks. Solo play continues from the last commit. A listen host first
  confirms it still holds authority under the [hosting policy](packages.md#hosting-and-community).
  Until then it admits nobody and writes nothing. Remote players see a lost
  host rather than a paused world.

Test each transition alone and in combination, with sleep both shorter and
longer than the connection timeout. Compare inputs, effects, cues and audio
with an uninterrupted run. The other player must keep playing on a dedicated
server throughout.

**Curves and paths.** Give keys in curves, gradients and splines persistent IDs. Declare units, sampling, interpolation, color space for gradients and behavior before the first and after the last key. Compare endpoints, coincident keys, a reordered key and the midpoint of each interpolation mode in the editor, cooked output and guest reads.

**Schema changes.** Preserve stable field IDs across renames. Migrate unit, type and default changes explicitly. Round-trip unknown optional fields. Reject unknown required fields before activation. Keep independent changes for insertion, enable, disable, sparse membership, buffer slices, removal and slot reuse. A save, diagnostic read or one peer’s acknowledgment cannot consume another reader’s changes.

**Activation and retirement.** Publish required links together before callbacks. Refuse a missing target or two objects that claim one unique target. Initialize once on construction and notify once per activation generation on restore. Preserve optional unresolved references as unavailable until identity and access match. Remap local IDs when adding the same scene twice. Carry only declared persistent roots to a new level. Cancel nonpersistent jobs, subscriptions, timers and handles before releasing their data. Wait for readers and GPU completion outside the tick. Define whether each dormant system freezes or advances analytically within a limit.

**Capacity.** Coordinate Bevy task pools, physics, content, guest processes and inference within available CPU time. Producers reserve bounded queue capacity. A slow reader may lose an obsolete presentation frame, never a committed action. Track tick debt, bytes in flight and queue age. Under sustained pressure throttle optional prefetch and maintenance, then limit expensive new pastes or physics spawns, then visibly change rate only as a last resort. Preserve accepted work, log the effective tick and rate, then restore 60 Hz first, reopen physics capacity and drain background tasks in bounded batches. This recovery trace is separate from a full-load pass.

## Network and authority

Use [Lightyear's shared registration](../../engine/lightyear/crates/core/lightyear/src/shared.rs) and a single replication backend. Keep authoritative components in Bevy. Generate or register only opted-in fields. Budget acknowledgments and baseline repair independently of voice and downloads. Bound retries. Age lower-priority updates to avoid starvation. An idle receiver still acknowledges. Filter fields by audience before serialization and invalidate queued fragments when membership changes.

Make replication, prediction and rollback independent opt-ins. Estimate their
traffic and history cost, refuse an incompatible schema before spawn, bound
correction and reset on a role change or exhausted history.

Directed messages are separate from replicated state. Give each one a
recipient, session generation, reliability class and expiry tick. Drop it when
the recipient leaves or loses the right to read it. Never deliver it to a new
connection generation or use it as the only record of durable state. Queue one,
reconnect the recipient and expire another. Neither may arrive.

- **Transport protection.** Encrypt and authenticate all game traffic, and
  authenticate each client before it can allocate session state. Use the
  selected transport's reviewed facilities and no custom cryptography. Bound
  handshake work, pending connections, bytes, messages and decoded sizes per
  source and in total. Never answer an unverified sender with more data than
  it sent. Limit each admitted connection too. Refuse malformed, replayed,
  truncated and oversized traffic without a crash, unbounded growth or harm
  to another player, and record a bounded reason. Return a player-safe
  disconnect reason. Daybreak owns the design and hostile cases. Check it
  under R4 and OPS-01 before any hosting beyond development.
- **Admission.** Match the server, mode, schema, policy, exact target lock and session generation. Keep progress UI distinct from facts the server may rely on. Derive session policy from server facts, never from a client's menu choice. Directory and verified account identity are separate. Direct and LAN play remain independent of Steam when locally eligible.
- **Visibility.** Track acknowledgment per entity and recipient. A consistent baseline records the covered change sequence. Apply only later deltas for the same generation and audience, once. Rebaseline on lost history. Test a creation and deletion during resync, confirmation before the predicted entity exists, delayed events after removal, repeated reconnect, rapid ID reuse and a reset while joining or with references outstanding. Synchronize an observer that controls nothing. Require no orphan entity, ID collision, stale recipient or duplicate effect.
- **Replay.** Retain the complete authorized correction set and its inputs, random state, slot generations, contacts, trigger membership, moving support poses and dependency versions. Match a predicted spawn by the stable player action key below. Restore and replay only in isolation at a matching quantized tick and acknowledged input frontier. Express movement relative to moving supports. Reconstruct every required body and joint in a predicted vehicle’s connected assembly. If any history, contact, dependency or version is missing, suspend prediction for that set and request a fresh baseline. Server history is bounded and read-only. No extra impulses, duplicate sounds, awards or damage.
- **Transfer.** Preserve logical server and session identity, current assignment, checkpoint, journal, timer state, input acknowledgments, permissions, bans, undo ownership and receipts. Change term, endpoint and connection generations. Recheck eligible consent and transferable state. Do not transfer personal credentials or operator powers. Keep package identity unchanged and notify SDK observers after takeover. No authority follows from elapsed time or a directory entry. The experience chooses its [host-loss policy](packages.md#hosting-and-community), while the platform guarantees one authority ([D-02](decisions.md)).
- **Failure.** Compare three peers split across a host loss, an undecidable two-peer case and a separately coordinated session. Require exclusive authority for admission, durable writes and external effects. Halt disputed writes and explain loss of readiness. Predeclare participant counts, devices, network conditions, workload, failure point and continuity limits. Compare host loss during grab, weld, item transfer and save to a matched uninterrupted run. Record every attempt, authoritative tick progression, worst input-to-result gap, visible frame intervals, missed inputs, correction size, audio, recovery time, bandwidth and standby cost. Continued local animation over a stalled world cannot establish seamless migration.

**Join credentials.** The development connection covers tests only.
Networking defines, with Daybreak review, how direct, LAN and dedicated joins
get credentials without a hosted account. Settle this before OPS-01.

### Input admission

Send movement intent as a WRECKSHOP message over Lightyear. Do not enable its
native input feature for movement. That [buffer](../../engine/lightyear/crates/inputs/inputs/src/input_buffer.rs#L177)
repeats the last action across a gap, while the first session requires one
movement per accepted input. Solo and listen players use the same rules.

- **Fields.** Carry the input stream epoch, sequence, target tick and intent.
  The server takes the player from the connection. Never trust an actor field.
- **Delivery.** Send held movement unreliably and repeat recent
  unacknowledged entries in each packet, with a proposed limit of eight.
  Send one-shot requests such as taking or releasing control reliably and in
  order. Acknowledge the highest settled sequence and report each refusal.
- **Window.** Accept a target tick after the last collected tick and no more
  than a proposed 16 ticks ahead. Hold it until Collect for that tick. Refuse
  anything further ahead. Bound entries per connection and refuse the excess.
- **Late.** Discard late held movement and report it. Move a late one-shot
  request to the next Collect once and record both ticks. Drop it if its
  stream, control or target generation has ended.
- **Missing.** Use neutral intent for that tick. Never repeat the last
  direction or invent a press.
- **Repeated.** Coalesce an identical entry. Refuse changed content under the
  same action key. For two held entries with one target tick, use the higher
  sequence.
- **Order.** Sort each tick's admitted requests by the [transaction order](#public-gameplay-contracts),
  never by arrival. Disconnect and revocation take effect in Collect before
  that player's inputs.

Test one tick early, on time and late, both window edges, a lost packet
recovered by repetition, a lost run, duplicates, reversed arrival and a
disconnect with inputs queued. Compare the accepted trace with an expected
list written from these rules. Swapping packet arrival must not change it.

### Correction and reconnect checks

The pinned [Lightyear correction loop](../../engine/lightyear/crates/replication/prediction/src/rollback.rs#L1329)
runs `FixedMain` again. Give prediction its own world or gate all live systems
during replay. Replay recorded movement intents against the matching collision
state. Do not advance live Landmass agents, drain live completions, tick the
authoritative Rapier world, commit guest actions, persist records, send packets
or replay presentation cues. Close a door and replace its navmesh during a
correction. Assert one live update per committed tick. Missing historical
geometry for a replayed intent requires a new baseline.

**Physics snapshots and determinism.** Never require identical physics across
operating systems, compilers or product versions. The authority's confirmed
state always wins. Within one build and target, restoring a snapshot and
replaying the same inputs must match an uninterrupted run exactly. Between
builds, compare against limits declared before the run and correct the rest.

- **Snapshot.** Trial the bindings' `serde-serialize` feature for isolated
  prediction and N3 restore in both dimensions. The pinned context skips
  pipeline scratch, deleted-collider records and queued events when it
  serializes. Take snapshots after writeback with those queues drained, carry
  the platform's own IDs and rebuild the rest. Durable saves keep versioned
  WRECKSHOP records and never store this layout.
- **Determinism feature.** Keep `enhanced-determinism` off at first. It cannot
  combine with `simd8`. Measure its cost and any reduction in corrections in
  2D and 3D on Windows now and on Linux during launch qualification. Enable it for every role only if it helps
  and supported load still passes.
- **Leads.** Engine owns the features and snapshot. Networking owns the
  correction comparison. Record snapshot bytes, capture and restore time and
  the first divergent tick. Omit contact state from one restore as the
  negative control and require the comparison to find it. Saturate the job
  pools, shut down during work and restore sleeping bodies against an
  uninterrupted run, in 2D and 3D separately.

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
Fire a predicted shot from the moving platform and reconcile it without
touching live physics. Repeat with a missing dependency and a guest without
replay support.
Require a fresh baseline for the incomplete set and continued authoritative
play for the latter. Run the applicable cases across all nine languages. Use the [two SDK verdicts](sdk-tests.md#two-independent-verdicts)
to compare guest reports with independent world and peer observations.

Start with a local player connected to a distinct server world for the
listen-host comparison. Compare input, ownership, confirmed transforms and
one-shot events for the local player and a remote player against dedicated
play. If using Lightyear's [same-world host](../../engine/lightyear/crates/replication/replication/src/server.rs#L75),
account for the local visibility path and [absence of host prediction](../../engine/lightyear/crates/replication/prediction/src/plugin.rs#L32).
Verify actual replication independently on a remote client.

On ordinary reconnect follow the [rejoin rules](#starting-and-joining).
Delay an old input and disconnect notification until after reconnection.
Neither may affect the new session. After takeover, refresh the directory
destination and expire stale invitations before accepting new joins.

**Actions across succession (OPS-02).** Scope the action key to the logical
session generation, stable player ID, input stream epoch, sequence and action.
Add an ordinal for each predicted spawn. Keep it across a qualified takeover
even when the link generation and authority term change. Start a fresh stream for new inputs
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
5. Compare generation time, query and replan tails, memory, tick impact, peak moving agents and invalid routes in the same headless worlds. Run on Windows x64 now and repeat on Linux during launch qualification. Keep debug visualizations and editor interactions as separate graphical checks. Record issues against the selected plugins and isolate any gap before comparing alternatives.
