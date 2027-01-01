# WS-310 — Worker expiry omits an authored movement step

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Repairing

**Owner** Daybreak Recovery

**Next** On completed source-matched native control receipts and peer review, bind refreshed native publications and qualify a current ordinary Protocol original. Admit a selected diagnostic only under its separately reviewed fixed interval, fresh original custody and exact release; preserve the original movement/deadline expectations and keep the underlying delay unproved.

## Finding

Protocol original `2C54DE1D-D270-4644-8AFD-FE4BF352F25F` records request `2387` for tick `2763`, worker PID `33332`, incarnation `1`, as expired after `2,922,800 ns`, with no returned request or incarnation. The matching worker log records a reply for that request. Host publication and lane commit retain x=-80 mm without applying the expired movement. Adjacent request `2386` commits -90 to -80 mm; request `2388` returns in 129,400 ns and continues from the retained state.

The omitted 10 mm step leaves authored A entry/dwell checkpoints at 0 rather than 10 mm and the exit readback at 90 rather than 100 mm. The original does not establish the underlying exchange delay or its causal relation to the separate role-barrier failure. No deadline, position expectation or acceptance rule is relaxed.

## Repair and review

The native supervisor has a 2 ms reply budget and a separate 500 ms silence limit. Authority `exchangeElapsedNs` measures from server `exchange_inner` entry to its recorded outcome, not supervisor submission or isolated guest execution. The server creates the absolute deadline after Collect and before Prepare; the exchange then caps it by entry plus 2 ms. Preparation or scheduling can therefore consume budget before submission. The source clock origins are now traced, but the original does not partition that budget or identify this overrun's cause.

Reviewed opt-in native diagnostic instrumentation and focused control sources are integrated. The absolute cutoff, original elapsed origins, guest wire, authored movement and refusal to commit late results remain unchanged by source review; the underlying runtime cause is not repaired or proved. Source-record repair FINISH passed, which is not runtime verification. Recovery owns this issue; independent reviewers retain their respective timing, activation, persistence and actual-evidence scopes. The native test graph remains frozen while its operator completes existing checks. Preserve all original evidence and held Full-data custody. See [Repair](repair.md) and [Review](review.md).

## Verification

The original failed Protocol run, its Host authority, worker log and authored checkpoints are preserved. The unchanged lane commit establishes that the expired reply did not receive late application credit. Current native control receipts, source/artifact pairing and any fresh ordinary or selected Protocol proof must be recorded independently; source integration and record checks earn no live or causal credit. The original worker disposal remains valid failed-run cleanup, separate from this movement defect and WS-307's role barrier. See [Verification](verification.md).

## History

- 2027-01-01 · Reviewed diagnostic/control source integration and the substantive repair-record update are complete. Signed repair FINISH passed; runtime delay attribution, current Protocol proof and full acceptance remain open.

- 2027-01-01 · MAIN assigned the request-2387 expiry trace under L107, then reserved WS-310 to Recovery under L110. Four substantive records initialized in Repairing state; underlying phase attribution remains unknown and protected inputs remain unchanged.
- 2027-01-01 · The caller walk refined the authority elapsed origin before any signed phase: server exchange entry differs from the supervisor's submission clock. Initial page bytes are preserved separately; no deadline or native source changed.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
