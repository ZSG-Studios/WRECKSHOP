# WS-178 — Preserve worker readiness cutoff and original failure

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Pending live verification

**Owner** Addons & Experiences
**Next** Match current lifetime controls before the credited Full run 5 release, then verify readiness, original failure timing, turnover and cleanup.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

Worker supervisor review found that readiness could publish at the deadline, pipe EOF could mask an observed child exit, and failure timing could include subsequent retirement.

## Repair and review

The supervisor distinguishes a real child exit from a pipe failure during idle, exchange and load. Readiness remains subject to the cutoff and the reported recovery interval starts at the original failure before retirement. Server independently reviewed the remaining three cases. The later ordinary schedule retains nine matching supervisor controls. The current supervisor source is 888F9567. Earlier evidence remains bound to its reviewed inputs.

## Verification

Match the launch-terminal worker-lifetime-positive and worker-lifetime-failed-cleanup leaves on current applicable bytes. A current matching lifetime receipt is Unknown. After the credited Full run 5 is released, retain the accepted Loaded witness, original worker_start/startupNs and recoveryNs from the failure instant, interrupted workerLost and its exit, replacement workerShutdown clean=true and its exit, and Host hostStop with its own terminal record. Verify current failure, lifetime and publication controls before awarding live credit. The original live result is Unknown.

## History

- 2026-12-31 and earlier, retained register history. The original entry records the following evidence and earlier disposition.

> FIXED, UNPROVED (wave 1, accepted by Server source review): a closed pipe now reports the child exit code. Proof: `native-rust-server/a-crash-during-a-requested-stop-reports-its-exit-code`, `a-worker-that-dies-during-load-reports-its-exit-code`, `only-a-closed-pipe-waits-for-the-child-exit`, plus the earlier six selectors. Earlier: Source and dedicated `native-rust-server` controls are released. Reconcile the exact WH30 filters, counts and platform mapping. Verify the existing cutoff, distinguish observed exit from transport failure, and record original failure timing separately from retirement. The original load witness and lifetime controls also support WS-171 and WS-051. Audit: the correction covers only the idle loop. A worker that dies during `exchange` or `load` is still reported as a pipe error and loses its exit code. Server accepted the three remaining case files by reading (56CD4315, 06FEFB9C, EAB237E7) against `supervisor.rs` 60720C01. BATCH-R2: the six cases in the closure map passed. Closes on (MAIN): (1) the three new cases and the earlier six named in the original Wasm Host review; three of the six still run in BATCH-R3; (2) `launch-terminal/worker-lifetime-positive` and `worker-lifetime-failed-cleanup` (BATCH-H3); (3) live, run 5 of `live-run-plan.md`: the accepted Loaded witness; the recorded attempt durations (`worker_start` lines, `startupNs`, `recoveryNs` from the failure instant before retirement; no absolute times needed); the interrupted worker by `workerLost` and its lifetime exit; the replacement by `workerShutdown` clean=true and its own exit; the Host by `hostStop` and its terminal record.

- 2027-01-01. Reconciled the applicable original proof and current integrated source. The issue remains open at the state above.
