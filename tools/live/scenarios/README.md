# First playable scenario

The PowerShell examples and PSD1 inputs below document the original
Windows evidence contract. Keep them for review and rollback. The shared
[workspace route](../../../markdowns/skills/tooling.md#portable-pipeline)
uses `xmake ws`, JSON and the [Launch domain](../../pipeline/domains/launch/).
Use the [stock plan](../../pipeline/domains/gameplay/plan/stock.json)
for offline checks. Its presence cannot establish a live session route.
The [session launcher](../../pipeline/domains/launch/session.lua) requires
the reviewed Daybreak provider for connection, admission and observations.
[Daybreak's provider](../../pipeline/domains/daybreak/launch.lua) has primary
Windows source paths for `EarlyMovement`, `H11`, `OfflineLocal`, `LaneLimit`,
`RejoinVariant` and `Protocol`. Each still needs its own release and proof. Keep
the reviewed JSON scenario, opaque hook identity and original pins together.
Check the [native helper](../../pipeline/domains/build/README.md#handoffs)
against `PrivateHelperSha256` and the client and server receipts against
`RoleBuildSha256` before each start. [Pin capture](../../pipeline/domains/launch/capture.lua)
collects identities. It cannot grant role admission or supply H11's
independently reviewed `H11StartupSelection`.

For `RejoinVariant`, preserve the reviewed registry and the distinct
crash-exit or still-live observation. `Protocol` requires its separately
reviewed incompatible image and correct B attempt order. Preserve the
[role lifecycle](../../pipeline/domains/launch/role_order.lua) and independent
closure for each selection. The default `Full` mode still requires the
distinct D-29 display or denial input and matching closed receipts.
The launcher holds `ContactDenial` for its original
fixture and observation owner release. [Trial collection](../../pipeline/domains/launch/trial_session.lua)
requires its own producer and observers. Preserve these refusals. No
other mode or legacy launcher can supply the missing evidence.
Never translate a retained pin in place or reuse its approval on a new
input. Follow [live admission](../../../markdowns/team.md#live-test-turnaround)
and the [Daybreak boundary](../../../markdowns/team.md#security-holds-and-daybreak).

[The scenario data](first-playable.psd1) supplies the ordered launcher steps,
client input blocks and independent checkpoints for LIVE-01 on Windows.
It never starts or stops a process itself. Use the registered
`experiences/movement/multiplayer` run and pinned role binaries.

## Windows staging and run order

Complete the [Stage 1 handoffs](../../../markdowns/plan/delivery.md#stage-1-handoffs)
before qualifying a Full run. Use primary Windows x64 main with
`WRECKSHOP_VALIDATION_SLOT` unset. Freeze the reviewed source after launcher
and scenario edits. Bind the client and server role binaries, the worker
adjacent to the server binary, and the primary Rust movement export.
Check the export against the same-source `check-addon movement-rust`
receipt and each role image against its build evidence.

1. Reserve an unused UTC review directory directly under
   `.data/testing/experiences/movement/multiplayer/`. It must already exist
   with no stage. The session launcher owns the later run ID.
2. Set `$scenario` to the absolute path of [first-playable.psd1](first-playable.psd1),
   `$reviewRun` to the review directory, `$guestSha` to the verified export
   digest, and `$hooks` and `$hookSha` to the approved hook script path
   and digest. Take `$commit` and `$sourceSha` from the reviewed snapshot.
   Compare staged program and file tuples to the build and guest evidence.
   The first identity command prints the NET4 project identity. Set
   `$protocolSha` to its independently reviewed digest before explicit
   verification and pin capture. Review wire registration separately.

   ```powershell
   $X = (Resolve-Path .\tools\xmake.ps1).ProviderPath
   $reviewStage = Join-Path $reviewRun 'stage/stage.json'
   $pins = Join-Path $reviewRun 'live.pins.psd1'

   & $X live-pin-snapshot
   & $X "--commit=$commit" "--source-sha256=$sourceSha" live-pin-verify
   & $X "--guest-sha256=$guestSha" live-stage $reviewRun
   & $X live-project-identity $reviewStage
   & $X "--protocol-sha256=$protocolSha" live-project-identity $reviewStage
   & $X "--commit=$commit" "--source-sha256=$sourceSha" "--scenario-file=$scenario" "--connection-hooks=$hooks" "--hook-sha256=$hookSha" "--protocol-sha256=$protocolSha" live-pin-capture $reviewStage
   ```

3. Keep the review stage and `live.pins.psd1` immutable and retain their
   separate hashes. After launch approval select one mode per invocation.
   Full is the default. Options precede the task, and `live-session`
   rejects `--offline`. For a variant set `$registry` to the absolute
   [registry](rejoin-variants.psd1) path, `$registrySha` to its reviewed
   digest and `$variant` to one of the proof IDs below.

   ```powershell
   & $X "--pins-file=$pins" "--connection-hooks=$hooks" live-session $scenario
   & $X --mode=EarlyMovement "--pins-file=$pins" "--connection-hooks=$hooks" live-session $scenario
   & $X --mode=LaneLimit "--pins-file=$pins" "--connection-hooks=$hooks" live-session $scenario
   & $X --mode=RejoinVariant "--variant=$variant" "--variant-registry-file=$registry" "--variant-registry-sha256=$registrySha" "--pins-file=$pins" "--connection-hooks=$hooks" live-session $scenario
   ```

The session creates a fresh run ID and stages again before the approved
hook runs. It compares stable role and staged-file tuples and the project
identity to the reviewed pins. Each `stage.json` includes its own run ID,
so retain the review and launch manifest digests separately.

## Collection scope and receipts

- **Full** starts the movement host and waits for readiness. It starts
  the guest-free Blank client using the same client image, waits for the
  independent menu and camera witness, and stops Blank cleanly before
  starting A. It collects all 25 checkpoints and the protected controls,
  including clean return and return after old-peer expiry.
- **EarlyMovement** skips Blank and protected controls. It collects the
  A baseline, entry, dwell and exit, then the B first baseline. B observes,
  and the A script ends at exit. B, A and Host stop cleanly in that order.
  Its receipt uses `evidenceLayer=early-movement-diagnostic` and
  `liveAcceptance=partial`.
- **LaneLimit** runs the first-playable scenario with a separate boundary
  plan. A takes control before passive B joins. The mode collects six
  checkpoints covering the clamp at each end of the lane, a stationary
  outward input, and an inward recovery. Leave qualification, frame
  control, and update-timing opt-ins unset. Use reviewed pins containing
  `LaneLimitPlannerSha256` and `LaneLimitAdapterSha256`. The receipt uses
  `evidenceLayer=lane-limit-collection` and awaits an independent verdict.
- **RejoinVariant** collects one proof per fresh host and worker. The run
  records bind the digest of `rejoin-collection.json` alongside the
  materialized plan and registry. The receipt uses
  `evidenceLayer=rejoin-variant-collection`, with an independent verdict
  still pending.

Keep logs, scratch and validation files under the actual mirrored run ID.
`launcher.json` binds observed processes and staged inputs. `result.json`
reports the collection outcome. Full uses `evidenceLayer=launcher-collection`
and leaves live acceptance pending independent normalization and comparison.
Record graphical witness and performance verdicts separately. Use
`live-frames` with the role and validation directory to inspect frame
evidence. When human inspection is required, review the digest-matched frame
before credit.

## Launcher and input contract

- The launcher records a future authority `AnchorTick` at least 300
  ticks ahead of an observed host tick. Lag, a missed target, early exit
  or a missing signal leaves the affected result failed or incomplete.
- [The input materializer](plan.ps1) writes each named script to its
  attempt's private scratch file before launch. Each row contains the
  earliest eligible confirmation, server target tick and public action.
  Rows become eligible six ticks before their target. One dispatch can
  consume several rows using the latest confirmation after receive.
  Require that actual confirmation on the input record. A dispatch at or
  beyond the target misses the row, even if an earlier observation in
  the same update was eligible. B:3 has no script.
  Use public Begin to select movement and keep B:3 observing only.
- `Wait.Signal` is a stable observer key. `host-ready` and
  `blank-menu-camera` are launcher prerequisites. Other keys are QA sample
  IDs. Resolve each from committed authority and confirmed recipient evidence
  at its specified tick. `Attempt` with `By` selects the first actual
  baseline for that attempt and applies an upper deadline. Use matching
  authority evidence at that baseline's tick. Never emit a marker from this
  plan or substitute an expected field for actual evidence.
- `Stop.Mode` distinguishes normal leave from an explicitly approved owned
  crash. `Before` values are deadlines relative to the authority anchor.
  Require observed retirement of B's old connection and release of its
  control, then A's movement, before admitting B's next baseline as evidence.
  For B:1, retain the local disconnect and the matching Host retirement
  separately. Keep an unknown native reason as recorded. Require A's Take
  and one 10 mm move right after retirement and before B:2 admission.
  Crash timing and the separate replacement proofs are defined below.
- A `Control` row names a separately reviewed host control. Resolve it
  through the approved owner and confirm setup before its scheduled input
  can collect. Restore state between rows as required by the policy.
  Unsupported control, absent receipt or unavailable signal leaves that step
  held. The scenario defines no privileged command, credential access,
  injected authority result or process action.

## Independent checks

An initial X of −100 mm, 10 mm per accepted movement and the fixed lane
sensor yield the X and cumulative hit values in the sample table. The first
crossing pauses at +10 mm for 60 confirmed ticks without another begin.
Before the first B attempt, A is outside at +100 mm with one hit and still
owns the body. B's first baseline matches that authority tick and plays no
earlier cue. A releases, then B crosses the same body back to −100 mm and
raises the cumulative hit count to two.

At offset 950 both Take inputs are sequence 23. Bind the reviewed fixture
identities so A precedes B in the stable actor tie-break. At offset 1020 B's
sequence 24 precedes A's sequence 26. For both rounds require the same target
tick on the two actual inputs, one owner, one refused contender with reason,
and only the winner's accepted motion. The two adjacent B moves provide an
opportunity for the real unacknowledged-input resend. The evidence must show
an actual repeat of one action key and a single effect for it. No repeat in
the trace leaves that control open. Opposite packet-arrival-order variants
also require observed receipt order independently of this schedule.

Keep the ordinary A/B release and fresh take evidence, the held-control
disconnect and both B baseline epochs. Check cue deliveries per recipient:
no historical cue on either rejoin, one acknowledged begin per entry, and
no added cue during dwell. Use the QA inventory for the full policy and
fault expectations, including hidden-field observations, unchanged state
on refusal and continued tick progress during faults. A client observation
must use last-confirmed fields at the exact authority tick, independently
of render interpolation.

The ordinary sequence controls offered inputs. Loss, a refused expected
positive, a different actor ordering, a late one-shot remap, or changed
geometry must be recorded and leaves the affected evidence open. Do not
adjust the expected output to fit the result.


## Materialized launcher plan

Dot-source [plan.ps1](plan.ps1) and call
`New-LiveScenarioPlan -Scenario $scenario -Pins $pins -ScratchDirectory $paths.testing -AnchorTick $anchorTick`.
Use an existing run directory under `.data/testing`. The function creates
`scenario-inputs` once and returns the full script paths and SHA-256 pins.
The caller supplies the exact commit, protocol and connection-hook digests
and the client, server, worker and module digests in `ArtifactSha256`.
Use `ConnectionHooksSha256` or `HookSha256` for the hook pin. Verify actual
inputs and choose the anchor from an observed host tick before calling.

Use the returned `Signals` as selectors for real logs. `ConfirmedTick`
requires the exact planned authority tick, `FirstBaseline` requires the
first real baseline from the selected process by its deadline, and
`BeforeTick` carries absolute stop or control deadlines. A, B, BClean and
BCrash label distinct processes. `Player` and `Attempt` retain the logical
participant. The plan does not assign actual epochs, author proof rows or
read connection files. Provision each client immediately before its own
launch through the approved hook. Neither the anchor nor a planned
deadline extends a ticket or reconnect window.

## Rejoin proof variants

The main 25-checkpoint run covers return **after old-peer expiry**. It supplies
no inside-timeout replacement verdict. B:2
crashes while holding at the sampled point and before anchor + 2780.
The `b-crash-away` selector requires observed B:2 timeout and retirement
before A's take at +3440. Check the configured 10-second interval on
authority-side connection evidence and check that the old control and
audience have retired before A is admitted. The 660-tick scheduling gap
allows timeout and observation work. It does not supply proof by itself.
A drives at +3460, the host samples +3474, then B:3 starts and its first
baseline is due by +4074. This sequence leaves the clean rejoin unchanged.

[rejoin-variants.psd1](rejoin-variants.psd1) supplies two independent proof
IDs for RejoinVariant, each using a fresh host and independently observed anchor.
`Get-LiveRejoinVariantInput $registry $proofId $role $anchor` emits the
ordinary immutable script rows for the two attempts. Record each written
script's SHA-256 before starting its process. The variant registry is a
handoff for the reviewed variant runner. It is separate from the main
25-checkpoint launcher manifest and adds no samples to that capture.

- **crash-rejoin-inside-timeout** starts the fresh replacement immediately
  after observed crash exit. Do not wait for expiry or an A-away move.
  Record retirement by replacement and replacement activation before the
  old connection's configured timeout using the authority clock, then
  observe a fresh baseline and one public move.
- **concurrent-same-player** starts the replacement while the original
  process and its connection are still observed live. Retain both actual
  handoffs. The original offers left and the replacement offers right
  at the same planned target. Require only the replacement's 10 mm
  effect. If retirement prevents the old client from offering its input,
  record retirement and absence of its effects. A test requiring an
  observed rejected old request still needs that separate evidence.
  `CleanIfRunning` is a runner action for the owned original process only.
  If it already exited, record the observed exit.

For both runs, start the original with its normal public movement controls
so the baseline has one historical contact. Match the original cue to
the validated worker acknowledgement by cue ID and tick. Use its
`beginTick` to find the earlier physical begin on the same body.
Verify the new baseline shows the same body, current position, revision
and hit count with no replayed cue.
The separate runner must correlate real role and lifecycle records, with
retirement before the new attempt can affect state or receive its
baseline. Provision a fresh attempt just before its own launch through the
approved Daybreak hook. The variants neither inspect tickets nor choose
the identity or replacement mechanism. Never infer elapsed time from an
offset or compare unsynchronized clocks.
