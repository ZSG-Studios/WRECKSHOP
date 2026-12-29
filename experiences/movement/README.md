# Movement

The `movement` experience selects `movement-rust@0.1.0` in its client and
server profiles. The [Stage 1 LIVE-01 plan](../../markdowns/plan/runtime.md#first-playable-session)
calls for one headless authority, one supervised server worker and two separate
graphical Windows clients controlling the same body. This page records
source-derived expectations and a reproduction sequence. Live execution,
contact ticks and client guest execution remain to be verified separately.

## Fixture selection and session policy

Scripted clients and supervised live tests ignore physical game controls,
including camera, menu and quit keys, for the entire session. The runner can
still request shutdown, and you can close the window. For manual play, launch
without a script or live supervision. Capture alone leaves controls enabled.

The [experience manifest](experience.toml) and both [client](client/profile.toml)
and [server](server/profile.toml) experience profiles select the exact Rust
fixture. The [live selector](../../game/runtime/selection.rs) requires
`movement-rust@0.1.0` from `addons/rust/movement` and reads the selected
export under `addons/rust/movement/addon.wasm` in the project's export root.
Use the exact checked module digest and staged profile bytes throughout a
LIVE-01 run. The Rust source and public movement ABI v2 stay fixed for this
fixture. Other languages retain their independent fixture checks.

The addon [server profile](../../addons/rust/movement/server/profile.toml)
declares `requests = ["movement", "read_x", "contact"]`. The [client addon
profile](../../addons/rust/movement/client/profile.toml) declares no requests.
Those server names state which capabilities the package asks for. The server
owns the session policy and grants only what both the declaration and the
policy allow. A missing request list is empty. The ABI uses bits 0, 1 and 2
for movement, reading X and contact respectively.
[Session policy](../../markdowns/plan/runtime.md#session-policy-for-the-test)

## Check the guest and identify the live roles

From the repository root after [Windows setup](../../markdowns/wasm.md),
use the workspace task to check just this guest in the standalone worker.

```text
xmake ws --offline test-case native-guests/rust-shared-abi-v2
```

The command builds the selected Rust fixture and runs the worker's
`movement-abi-v2` check. Preserve its [per-case receipt](../../markdowns/wasm.md#current-launcher-outputs)
and module hash. The separate package export at
`.data/exports/addons/rust/movement/addon.wasm` requires its own matching
build and staging evidence. This check supplies standalone guest evidence. LIVE-01
requires separate role builds and live observations.

Before an authorized live run confirm the selected backend preserves the
Windows publication contract. `build-client` must publish the default client
at `.data/build/live/client/wreckshop.exe`. `build-server` must build with
`--no-default-features --features server` and publish the headless host and
its worker at `.data/build/live/server/wreckshop.exe` and
`.data/build/live/server/wreckshop-worker.exe`. The development binaries
accept `--host movement <bind> <session-dir>` and
`--join movement <server> <connection-file>` for their matching roles.
The Windows staging route must bind all three role image hashes, the
profile bytes and the checked module hash. Use the [launch domain](../../tools/pipeline/domains/launch/)
and actual stage receipt to identify the approved artifacts. Keep legacy
stage evidence separate when the launcher changes.

For Lightyear, retain each role's `movement_protocol` line with the tick
rate and message and channel hashes. Record the registration comparison
including the component hash separately from package or module identity.
Join observations by session, stable body ID, confirmed tick and recipient
connection epoch. An input sequence identifies an action within its epoch.
The server associates the action with its admitted player; the transport
intent carries no actor field. A fresh connection epoch after rejoin
receives the current baseline. Keep these transport identities distinct
from the owner, generation and sequence in the private worker exchange.
[Shared transport protocol](../../game/shared/networking/protocol.rs)

## Authoritative lane

The server starts the body at `(-100, 0, 0)` mm and advances the lane at
60 Hz. Positions in the ABI and confirmed observations are signed integer
millimetres. Physics uses metres in a right-handed world with Y up and −Z
forward. The lane runs along X. Left is `dx = -1`, right is `dx = 1` and
neutral is `dx = 0`. An accepted direction selects one 10 mm stride on its
committed tick, clamped to the inclusive range −9,000 to +9,000 mm. At either
limit an outward stride leaves X unchanged. The moving kinematic box has
25 mm half extents. The fixed sensor is centred at the origin and has half
extents of 50 mm on X and 100 mm on Y and Z.
[Server setup](../../game/server/simulation/mod.rs) · [Lane geometry and step](../../game/shared/physics/lane.rs)

A tick applies accepted motion before Rapier synchronizes the transforms. After
writeback, the lane reads entry and exit events for the body–sensor pair and
records `began`, `ended` and `overlapping` on the completed physics sample.
For a begin detected in tick N, the planned guest input carries the begin
pulse on the next permitted snapshot and retains N as the physics sample
tick. Record the detection tick, guest exchange and committed acknowledgement
separately. Continued overlap and exit send no new begin. Restoring an existing
overlap seeds that state without emitting an entry. A disabled collision pair
must yield no entry or exit for the same crossing.
[Tick and snapshot order](../../markdowns/plan/runtime.md#one-authoritative-tick)

## Reproduce and observe

1. Start A alone. With A in control, apply 11 accepted right strides from
   −100 mm to +10 mm. Hold there for several ticks. Expect one entry, one
   acknowledged hit and no repeated cue during the hold. Apply nine more
   right strides to +100 mm. Expect one exit and no added hit.
2. Join B after A has exited. At B's first confirmed baseline expect X =
   +100 mm, A in control and one hit, with no earlier cue. Pass control to B.
   Apply 11 left strides to −10 mm, then nine more to −100 mm. Expect one
   additional entry and acknowledgement, one exit and two cumulative hits.
3. For both clients, compare the same body at the same confirmed authority
   tick. Record X, owner, revision, contact count and newly delivered cue
   IDs from independent host and client observations. Correlate accepted input,
   worker reply and displacement by request ID and committed tick. Compare
   last-confirmed state independently of interpolation. On clean and crash
   rejoin, confirm the new epoch starts from the current baseline with no
   historical cue. Use the [LIVE-01 acceptance checks](../../markdowns/plan/acceptance.md#first-playable-decision)
   for the remaining controls and [diagnostics plan](../../markdowns/plan/diagnostics.md#frame-and-tick-recorder)
   for capture requirements.

The [scripted checkpoint schedule](../../tools/pipeline/domains/gameplay/plan/stock.json)
samples after the movement bursts. The [legacy ABI reference vectors](https://github.com/ZSG-Studios/WRECKSHOP/blob/305459cd8e103b65a2d7c4fe1e402a0e373acfe4/tools/tests/multiplayer/movement-vectors.psd1)
also use −70 mm for an inside sample and +80 mm for an outside sample. Those
are separate reference positions from the scripted +10 mm and +100 mm
checkpoints. The [recipient comparison schedule](../../tools/pipeline/domains/gameplay/compare/checkpoints.json)
uses named checkpoints and cue deltas. The exact physics edge tick still
comes from the authority's Rapier observation.

## Movement ABI v2

The [public C header](../../sdk/abi/abi.h) and [Rust bridge](../../addons/rust/movement/shared/src/bridge.rs)
both use twelve little-endian 32-bit words (48 bytes). Counting words from zero,
request words 6–10 are `x_mm`, `dx`, `contact`, `steps` and `hits`.
Reply words 6–10 are `dx`, `observed_x_mm`, `steps`, `hits` and
`contact_ack`. The live binding and worker carry the same words in order,
preserving the signed two's-complement bits for direction and X.
`observed_x_mm` echoes the supplied observation. The host records the
post-physics X separately.

The Rust guest advances `steps` by one per successful exchange, including
neutral, and advances `hits` by one only when the request carries a begin
pulse. `contact_ack` echoes that pulse. Use the recorded pre-call counters
when checking a reply. Count accepted displacement and elapsed authority
ticks independently of the ABI step counter.
