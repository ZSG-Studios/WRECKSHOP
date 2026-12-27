# Live multiplayer and addon contracts

[Plan](README.md) · [Core game](core.md) · [Audit](audit.md) · [Authoring](editor.md) · [Packages](packages.md) · [Acceptance](acceptance.md)

## Who owns what

| Owner | Responsibility |
| --- | --- |
| `engine/bevy/` | One ECS world per running simulation, schedules, transforms, assets, state, input, presentation and diagnostics. Separate preview and prediction worlds when isolation is needed. |
| `game/shared/` | Typed gameplay data, protocol registration, package identity, schemas, clock configuration, physics integration and the rules needed by both ends. Shared source compiles into consumers. |
| `game/server/` | Session membership, decisions, admitted input, permission policy, authoritative Rapier state, persistence and committed effects. A listen host uses the same rules. |
| `game/client/` | Local input, focus, camera, presentation, interpolation, UI, audio and opt-in prediction. The camera, controlled character, seat, player and connection each have a distinct identity. |
| `game/runtime/addon-host/` | Resolve session selections, run the worker lifecycle, prepare snapshots, correlate replies and submit proposed commands to the owning realm. Keep grant decisions with the authority. |
| `game/runtime/addon-worker/` and `bindings/` | Isolated execution and a versioned exchange. Keep `wreckshop-worker` and its existing validation modes working. Host and worker agree on exact data layout. |
| `sdk/` | Public ABI, generated contracts, language adapters, diagnostics, examples and shader contract. Do not expose Rust memory layouts, Bevy entity internals or private Sandbox functions. |
| `addons/<language>/<type>/` and `experiences/<id>/` | Package-local behavior, assets, shaders, validation and realm profiles. An experience selects versions and a mode. Install examples separately so another author's mode can reuse one unchanged. |

## Before the first session

**World identity.** Use persistent world, entity and asset IDs for data that outlives a process. Resolve a live handle against world epoch, owner, slot, generation, kind and realm. Keep these details in the host registry wherever ABI v2 lacks a field. A client connection or Bevy entity index alone cannot name persistent state.

**World test.** In a headless Bevy app create A at (2, 0, 0) and child B at local (0, 3, 0). Check B at world (2, 3, 0). Reject a cycle without changing either object. Detach B preserving world pose. Destroy A, reuse its slot for C and refuse A's old nonzero handle. Save and restore with fresh live handles and stable IDs. Repeat with one and multiple job workers and compare canonical state, event order and the first difference. Keep transient runtime IDs out of saved equality checks.

**Units and time.** Start with metres, kilograms, seconds, radians, right-handed Y-up and forward −Z. Display editor angles with explicit units. Distinguish simulation ticks, wall-clock deadlines, presentation frames and audio time. Carry quantization and origin in the schema. Test transforms at origin shifts, parent changes and cell boundaries.

**Role split.** Keep offline catalog inspection. Today [shared networking](../../game/shared/networking/mod.rs) installs both roles together. Move role selection to startup and leave shared protocol registration in shared code. Compose client, server and test apps from explicit plugin groups. Avoid opening a window, creating a GPU device or requiring audio on the dedicated server. Check the server dependency graph as well as runtime startup. Add the Lightyear server endpoint, two connection entities, protocol version, package agreement, input message, replicated object and ownership state. Test an offline local session against the same server rules.

**Time integration.** Set Bevy fixed time, Lightyear and Rapier from one 60 Hz configuration. Use Rapier's [fixed schedule hook](../../engine/rapier/bindings/bevy_rapier/src/plugin/plugin.rs) and an explicit fixed timestep. Check phase order against Lightyear's receive, tick and send schedules. Count physics steps and published ticks over varying render rates, catch-up, pause and slow frames. Keep 2D available for other experiences. Begin this yard in 3D.

## One authoritative tick

Implement these phases as ordered system sets in Bevy's existing [schedules](../../engine/bevy/crates/bevy_app/src/main_schedule.rs). Collect frame input once, consume it by tick and keep presentation work at frame rate. Count zero, one and several fixed steps per rendered frame. Separate network receive and send cadence from simulation frequency. Order the authoritative systems explicitly around Rapier in `FixedUpdate`. Ensure deferred writes are visible to dependent systems. Queuing Bevy `Commands` alone provides no transaction rollback.

| Phase | Work and observable boundary |
| --- | --- |
| Collect | Read session changes, sequenced client intents and ready work. Drop duplicates, stale sessions and expired input. Resolve actor, target and revision. Choose the current controller before invoking a guest. |
| Prepare | Apply previously approved structural work. Freeze a read view at the tick boundary. Supply only granted data. Record command order and a bounded deadline for each result. |
| Decide | Correlate the worker reply, recheck ownership, grants, limits and current revisions. Stage all effects of one transaction. Reserve resources and validate every command before changing the live world. |
| Simulate | Commit each accepted transaction once. Order control changes before Rapier `SyncBackend`, then `StepSimulation` and `Writeback`. Run each active space once per tick. A rejected transaction has no observable effects. |
| Finish | Normalize contacts, update transforms and descendant poses, queue structural work for its next safe boundary and assign stable event IDs. Feed begin-touch into the next permitted guest snapshot. |
| Publish | Replicate committed state by audience. Record separate cursors for saves, connections, diagnostics and observers. Dispatch asynchronous services with receipts. Never block the simulation indefinitely waiting for a worker, disk or network. |

Keep authoritative physics in world space. Use forces, motors and joints for dynamic bodies. Use validated poses for static or kinematic bodies and explicit rules for teleportation. Reject unsupported scaled shapes. Report late or skipped work rather than silently changing tick length.

## First playable session

The script below specifies a future test. Today's [catalog](../../game/runtime/addon-host/mod.rs) and [worker checks](../wasm.md) are prerequisites. Keep their commands usable while adding a separate live exchange.

1. **Prepare.** Build `movement-rust@0.1.0`, capture its exact module identity and resolve [movement](../../experiences/movement). Start a headless host, an isolated worker and two separate graphical clients, A and B. Record role, platform, source, profile, module, protocol and tick rate. Each client shows a camera, floor, visible object, ownership and connection state.
2. **Bind.** Run the [unchanged Rust fixture](../../addons/rust/movement/shared/src/addon.rs) in the server worker. Both [client](../../experiences/movement/client/profile.toml) and [server](../../experiences/movement/server/profile.toml) profiles select it. The first proof requires live server execution. Show replicated results in both clients and report client guest execution separately as pending until tested. Any client instance has independent state and presentation rights only.
3. **Move.** As a first implementation, use a position-controlled kinematic object with a collider on a marked X lane and a fixed sensor. A requests control and moves right. The host applies a small fixed displacement only from an accepted guest reply. B sees the same object and can take control on release. Require a real Rapier overlap, separation and second entry. Report each acknowledged begin once.
4. **Compete.** Send conflicting requests from A and B in one tick. Resolve the winner by a documented stable ordering. The loser receives a reason. Repeat with swapped roles, repeated input and a disconnect while holding control. Require one owner and one movement per accepted input.
5. **Observe.** Compare authoritative and last-confirmed positions in integer millimetres at the same tick after delivery, independently of interpolation. Match ownership, revision and contact counters. Keep a short trace tying input, guest output, committed effect and each client observation together.
6. **Disprove a bypass.** Repeat the same input with the addon disabled and then with movement denied. No input-driven displacement is allowed. Repeat with permitted movement and hidden position or contact. Observe zeroed withheld fields. Restoring the grant must permit movement again.
7. **Recover.** Run every fault case below. Reconnect B after the object has moved. Deliver the current baseline without replaying old contacts. Repeat with a third late observer for the construction milestone. Exercise loss, jitter, duplication and reordering on a controlled test connection.
8. **Qualify.** Keep same-machine loopback, two-machine LAN, Windows/Linux cross-play and later macOS evidence separate. Report first divergence, pending work and terminal verdict per participant. A window, a plugin smoke test and a worker fixture alone cannot close this check.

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
| Worker loss | End only the test worker mid-request. Keep the host responsive, discard in-flight work, restart with a fresh generation and last committed state, then complete a new request. No old response or sound may reappear. Exercise a bounded retry limit and visible disable state. |
| Isolation | A failed store or invalid batch leaves other packages, private data and authority untouched. Record cold start, first response, recovery time, peak memory and remaining work. |

## From movement to construction

- Build spawn, grab, rotate, snap, freeze, duplicate, weld, hinge, remove and undo as public operations. Record actor, affected IDs, previous state and revision. Reject excessive range, quota overflow and undo after conflicting edits. Keep private undo history scoped to its owner.
- Make a hinged gate using a replaceable C++ tool. A C# sensor watches an angle threshold and emits a typed event. A separate Luau alarm consumes it. One crossing produces one sound. Save the gate partly open, restart, reconnect and verify the same joint, ownership and pose without a repeated cue.
- Run the same sensor artifact unchanged on the gate, a steering arm and a rotating bridge in three experiences. Remove the alarm, replace the tool, and reuse a race and checkpoint package in two different games. Keep official packages on the same public contracts.
- Expand Sandbox to precision alignment, grid and angular snapping, collaborative ownership, blueprints, vehicles, seats, steering, motors and suspension. Paste a contraption twice with remapped IDs, rebind external references explicitly and delete one copy independently. Revoke driver control on disconnect.
- Qualify compact static building blocks, dirty-region collision and replication, streamed cells, support and damage, bounded collapse and resumed destruction separately. Keep gameplay fragments authoritative. Test these workloads independently from the dynamic yard.

## Creator API and networking

**Contracts.** Define named provider slots for movement, spawn, tools, HUD and round rules. A blank mode runs with a free camera and none of the Sandbox defaults. Support independently replaceable health, combat, inventory, camera, interaction, objectives, weather, teams and navigation behavior. Expose typed queries, read views, commands, events, cancellations and asynchronous receipts. Generate bindings, examples, diagnostics and documentation from a shared schema. Trial missing primitives with a second use case.

**Actions.** For operations open to addon modification, gather read-only decisions and permitted modifiers, recheck the combined proposal at commit and notify observers after success. Use ordinary Bevy systems for internal work. EGP's handler names and global dispatch conventions are optional. A late refusal leaves no partial change. A failed observer cannot reverse a committed action. Separate rights to use a contract on one's own object, attach it elsewhere, read and write fields, listen, send, check and modify. Return one result per batched ray or shape query in input order, including miss, invalid and unavailable. Break equal-distance ties by stable identity.

**Execution.** A linked library shares its consumer's rights and budget. A runtime service is a separate owner with typed requests, timeouts and versioned replies. Content-only packages need no code instance. Bound CPU, memory, events, requests and outstanding work by owner and realm. Share verified compiled code where possible, never mutable guest memory. Compare serial and parallel execution on the same input with deterministic commit order. Track deployment bytes separately from incremental live memory and runtime cost.

**Memory measurement.** Run the same active workload with one and sixteen independent guest stores. Touch their private state, wait for steady operation and report the change in total private committed bytes divided by fifteen. Record the host and all workers, cold and warm conditions, peaks, parked state and wake cost. Compare matching platforms and profiles. Retain each language's result and a mixed session separately.

**Language scope.** Keep Rust, C, C++, Zig, Odin, C3 and AssemblyScript direct guests. Keep C# on managed .NET 11 Mono WASI, Luau on its guest interpreter, JavaScript on QuickJS and TypeScript compiled to JavaScript for that runtime. Test every package independently. Qualify actual SDK behavior, cold and warm starts, park and wake, recovery and live instance scaling for each advertised language. A shared runtime download alone cannot prove a shared memory saving.

**Replication.** Default fields to local. Declare authority, recipients, precision, cadence, priority, history and prediction separately. Register these contracts through Lightyear and its Replicon backend. Provide a byte and history estimate. Give control and acknowledgements priority over bulk state, downloads and transient voice. A baseline includes visible cells, entities, constraints, ownership, active tools and animation. Bound deltas until acknowledgement. Discard obsolete views on relevance or role changes. Test idle clients, loss of history and resync.

**Prediction.** Start shared assemblies with server simulation and client interpolation. Add local movement and grab-target prediction after measuring corrections. Restore only the opted-in prediction world, including related joints, contacts and proxies, then replay unacknowledged inputs. Never rewind the live simulation. Query bounded historical shapes for adjudication. Deduplicate predicted effects by identity. Delay irreversible rewards and saves until confirmation. Capture the first divergent tick across platforms without assuming bit-identical physics.
