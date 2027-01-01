# Verification

[Overview](README.md)

Match the launch-terminal worker-lifetime-positive and worker-lifetime-failed-cleanup leaves on current applicable bytes. A current matching lifetime receipt is Unknown. After the credited Full run 5 is released, retain the accepted Loaded witness, original worker_start/startupNs and recoveryNs from the failure instant, interrupted workerLost and its exit, replacement workerShutdown clean=true and its exit, and Host hostStop with its own terminal record. Verify current failure, lifetime and publication controls before awarding live credit. The original live result is Unknown.

## Dated evidence

- 2026-12-31 and earlier, retained register history. The original entry records the following evidence and earlier disposition.

> FIXED, UNPROVED (wave 1, accepted by Server source review): a closed pipe now reports the child exit code. Proof: `native-rust-server/a-crash-during-a-requested-stop-reports-its-exit-code`, `a-worker-that-dies-during-load-reports-its-exit-code`, `only-a-closed-pipe-waits-for-the-child-exit`, plus the earlier six selectors. Earlier: Source and dedicated `native-rust-server` controls are released. Reconcile the exact WH30 filters, counts and platform mapping. Verify the existing cutoff, distinguish observed exit from transport failure, and record original failure timing separately from retirement. The original load witness and lifetime controls also support WS-171 and WS-051. Audit: the correction covers only the idle loop. A worker that dies during `exchange` or `load` is still reported as a pipe error and loses its exit code. Server accepted the three remaining case files by reading (56CD4315, 06FEFB9C, EAB237E7) against `supervisor.rs` 60720C01. BATCH-R2: the six cases in the closure map passed. Closes on (MAIN): (1) the three new cases and the earlier six named in the original Wasm Host review; three of the six still run in BATCH-R3; (2) `launch-terminal/worker-lifetime-positive` and `worker-lifetime-failed-cleanup` (BATCH-H3); (3) live, run 5 of `live-run-plan.md`: the accepted Loaded witness; the recorded attempt durations (`worker_start` lines, `startupNs`, `recoveryNs` from the failure instant before retirement; no absolute times needed); the interrupted worker by `workerLost` and its lifetime exit; the replacement by `workerShutdown` clean=true and its own exit; the Host by `hostStop` and its terminal record.

- 2027-01-01. Reconciled the applicable original proof and current integrated source. The issue remains open at the state above.

## 2027-01-01 — p14 independent terminal and ready-time reconciliation

The nine named native supervisor controls have a closed ordinary carrier, First196-E `69403343-2FDC-4430-853F-64F133AD4489`, master `C4E02837224613864FB306EAA018917A4C852E9C2ED79443FA35C06C4C80A7E4`, pass with 196 completed and diagnostic=false, terminal 09:08:31 UTC. The actual current supervisor is still `888F95675CBE8573567482605CFFD4A70ECE68A2120D320A2761D76E4D473E4C`, and all nine dedicated test-body hashes still match the saved original input joins. Their names are:

- `native-rust-server/accepted-load-requires-the-original-complete-frame`
- `native-rust-server/readiness-at-or-after-deadline-stays-unpublished`
- `native-rust-server/idle-pipe-eof-reports-only-a-confirmed-child-exit`
- `native-rust-server/lifetime-short-write-never-finishes-the-record`
- `native-rust-server/spawn-failure-without-child-keeps-launch-result`
- `native-rust-server/post-spawn-failure-keeps-child-identity-through-retirement`
- `native-rust-server/a-crash-during-a-requested-stop-reports-its-exit-code`
- `native-rust-server/a-worker-that-dies-during-load-reports-its-exit-code`
- `native-rust-server/only-a-closed-pipe-waits-for-the-child-exit`

The same original's ordinary companion controls passed: `a-slow-start-report-cannot-fail-a-good-start` receipt `1299250AC1AFBD5D834E00699CFDC5BD1B621A9FBCDADCB27CAC5B431908B050`, and `cancelling-an-unpublished-worker-reports-an-earlier-exit` receipt `F4FE820D239981D7EC643AAA6D892B5461D9FD8758CEC274364AF7959F5B59CF`. These are exact startup/report/cancellation assertions, not a genuine game recovery. Readiness at or after the deadline remains unpublished; a truly timely readiness is not made late by a subsequent slow diagnostic report. Confirmed native child exit remains distinct from pipe EOF; failure time remains before retirement. No new test or current native rebuild was performed by this reconciliation, and no unrelated changed source is granted coverage from that original.

The later ordinary launch-terminal carrier `F322EE08-C4F7-42A1-8B73-A9C8A8AB4299` passed 67 cases, master `15F278D10F33B63362141945D8715D9418CEC641D8E726B08F176F00D008D4D6`, terminal 12:23:48 UTC, diagnostic=false. Its exact pair leaves are positive `6DDD4DC176657601798BD1AC31F211B1CF85C1014CCB1869C93516D595AB7E02` and failed-cleanup `5AFEF930136A86713BC8F50C0A9CFBCAC95BCD6479A2A9DAC2FDA0E47708BFBF`, both pass. The actual current checker `970EDBC202672BAA289C5EAF839DF72737423E051DA5D33BC471DDC4E1C748A7`, checker contract `529620D4E5E01DB53F530705B087A30662EEFE0B5C250C8B2B7026B5B46C1E93`, lifetime reader and both exact unit wrappers match the original.

One bounded reuse gap remains: the pair imports shared `worker_lifetime_support.lua`, saved `050902E7BE6639A5C10BDA4BBCE9D2ABC7E1953628C14C21A97020108B3DAC2A` versus current `E0B28BCE9F7045B1FE6161F56B2380DDD4EC7A150E9FFF19B97A36C32AC7ACF6`. A matching completed receipt on the current support bytes was not bound in this review. Retain the real historical pair pass; do not call it missing or failed, but do not assert exact-current byte coverage. Resolve by reviewing only this support delta's applicability or binding an existing current completed pair before requesting any additional proof. No product defect is established by the hash change alone; unaffected original native controls remain retained.

The explicit live requirement still stands independently: credited Full run 5 with original accepted Loaded, attempt/startup and recovery durations from failure before retirement, interrupted workerLost and actual exit, replacement workerShutdown clean=true and its own exit, and Host hostStop plus terminal. A source match or simulated terminal cannot establish this. Current matching live original: Unknown. This entry is a scoped original/source reconciliation, not a test, new gate, live release or issue closure.
