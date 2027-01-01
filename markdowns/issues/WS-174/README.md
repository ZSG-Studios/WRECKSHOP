# WS-174 — Record worker fixture cleanup on failure

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Wasm Worker

**Closed UTC** 2026-12-31

**Archive UTC** 2026-12-31

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The worker-check runner wrote a failure receipt without inspecting or reporting fixture cleanup. A worker test that unwound after creating its own payload also needed direct cleanup evidence.

## Repair and review

The runner records whether the fixture directory is empty on both outcomes and preserves the primary failure if receipt publication fails. The existing script-guest case exercises a controlled unwind and checks the original error and removal of its test data. Test Infrastructure independently reviewed the producer and runner. The final failure-control revision was `30D0B6D2`.

## Verification

The 76-case worker-check suite passed with an empty fixture root. The retained script-guest leaf `797AD855`, cleanup receipt `9FECA680` and injected failures `43B8C413` establish success and failure reporting in the registered scope. Warden recorded MAIN acceptance on the ordinary Windows worker-check pass `1C490625`. Trigger for recheck: a change to the worker runner or fixture cleanup requires the script-guest case, both failure controls and scoped cleanup readback.

## History

- 2026-12-30 — Wasm Worker integrated cleanup reporting. An ordinary passing case alone left outer failure reporting open, so that control was added to the existing registered selector.
- 2026-12-31 — Warden recorded the ordinary Windows closure after the matching controls and suite passed.
