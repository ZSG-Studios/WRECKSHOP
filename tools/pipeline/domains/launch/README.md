# Live role lifecycle

The public owner is [live_roles.lua](live_roles.lua). [role_order.lua](role_order.lua)
lists every ordered start, barrier and stop that Launch accepts. Daybreak's
[provider](../daybreak/launch.lua) uses its [order projection](../daybreak/session_order.lua)
for RejoinVariant and Protocol and a [separate selection](../daybreak/full.lua)
for Full. Source integration grants no execution, contact or gameplay trial release.

Startup & Selection owns public Launch maintenance. Release QA reviews lifecycle
evidence. Daybreak owns provider admission and original observations. MAIN alone
admits verification under the [repair batch rule](../../../../markdowns/team.md#repair-batch-rule).

Launch checks the reviewed commit, source digest and ordered source rows against
the checkout before provider preparation and after a successful teardown.
LaneLimit pins refer to the portable [planner](../daybreak/plan.lua) and
[outcome reader](../daybreak/outcomes.lua). A prior shell-based pair needs a
fresh reviewed capture. Each client script must match its actual launch argument
and digest before launch and again before recording successful collection.

## Provider interface

Daybreak's `prepare(ctx,input,flags,deadline)` returns the provider. Launch calls
`provider.execute(ops)` once. Use the original session clock and call
`ops.check()` during waits. `ops.deadline` is the absolute Xmake monotonic
deadline in milliseconds. The following operations are synchronous and ordered.

- `ops.start(role,attempt)` uses `provider.request`, `confirm_start` and
  `started(role,attempt,pid,directory)` as before. Only the last callback has
  the real PID and the original `running.json` capture. Preserve each
  independent image, package, helper, script and role admission check.
- `ops.barrier(role,name)` is required at the boundaries in the three new
  orders. After observing the original event, Daybreak implements
  `provider.confirm_barrier(name,role,attempt,pid,capture,deadline)`. Return
  `{name=name,role=role,attempt=attempt,pid=pid,capture=capture,sha256=digest}`.
  The uppercase SHA-256 identifies the provider's retained original observation.
  The provider verifies its run, occurrence, evidence ID, inputs, authority,
  tick and deadline. Launch checks the binding to the actual child and records
  the digest. The other materialized waits and protected controls still belong
  to the provider.
- `ops.stop(role,"Clean")` calls `provider.request_stop(role,"Clean",deadline)`
  for the existing graceful path. Blank and Incompatible require their own
  no-session observations and local exit diagnostics.
- `ops.stop(role,"Crash")` calls `provider.request_stop(role,"Crash",deadline)`
  for authorization only. Check the original baseline, capture and tick window,
  record the intent and return true without writing a quit marker, cancelling
  or waiting for exit. Launch then requests one simulated crash through the
  supervisor that started that client. Only the retained process handle is used.
  Launch requires the matching request, PID, capture, role, attempt and observed
  code `0x57534352`, outer status 1, complete process accounting, empty tree,
  drained logs and successful cleanup. Cancellation, timeout and an unrelated
  nonzero exit cannot produce this verdict.
- `ops.stop(role,"CleanIfRunning")` is limited to the independently refused
  protocol candidate or the concurrent original after presentation and the
  final checkpoint. If still running, Launch uses Clean. If already exited it
  requires the matching exit and drained terminal, skips the graceful request
  and diagnostics and calls `stopped` with `ObservedExit`. This supplies
  termination evidence only.
- For Clean and Crash, `provider.diagnostics(role,pid)` returns the ordered
  stop lines, stderr lines and lossless baseline epoch. Crash requires a positive
  epoch and no stop lines or errors. `provider.stopped(role,pid,mode,evidence)`
  must independently verify the closed occurrence, original exit code,
  terminal hash, applicable timing and mode-specific evidence and return true.
  For the three new orders the evidence adds `capture`, `code` and
  `terminalSha256`. On bound clients it also includes `lifetime`, with original
  creation and exit FILETIME ticks as decimal strings. Crash adds `crash`
  from `terminal.json.simulated_crash`. The provider must handle a deliberately
  interrupted stream according to its original evidence contract. A missing
  required footer cannot become a clean stop.

## Scenario requirements

- **Full** needs an independently reviewed `D29StartupSelection` for
  `FullDisplay` or `AddonDenial` and the complete selected control and observation plan.
  Start Host once, finish Blank before A, cleanly stop B attempt 1, observe
  clean retirement and confirm BClean's first rejoin. Call
  `ops.barrier("Host","b-holds-before-crash")` before
  `ops.stop("BClean","Crash")` for attempt 2. A private wait alone does not
  confirm this checkpoint to Launch. Verify the matching peer expiry and
  away checkpoint before BCrash attempt 3.
- **RejoinVariant** uses the pinned registry and `input.variant` in a fresh
  host session. Map BOriginal to B attempt 1 and BReplacement to BClean
  attempt 2. Crash rejoin requires the original crash exit before replacement.
  Concurrent rejoin requires a fresh live observation before issuance and a
  second one immediately after the replacement frame. Call
  `ops.barrier("BClean","replacement-attempt")` on the first matching joined
  frame, before authority and baseline confirmation. The original may exit
  after this observation. Bind the provider's independent frame and clock
  records to the original supervisor's `before-replacement.json`,
  `after-frame.json` and final lifetime. Retain the native retirement,
  deadline, replacement and final recipient proofs.
- **Protocol** needs the separately reviewed image in `provider.incompatible`,
  its independently checked package and distinct protocol identity. Issue
  Incompatible as B attempt 1 after A movement. Observe the independent
  mismatch refusal even if the candidate exited immediately. Close it before
  the Host and A continuity checkpoints. Only then issue ordinary B attempt 2
  and verify its fresh baseline.
- The provider still owns `complete()`, `drain_workers()` and `release()`.
  EarlyMovement, H11, OfflineLocal and LaneLimit retain their existing provider
  callbacks and clean role order. Collection never grants independent acceptance.
