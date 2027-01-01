# WS-061 — Bind selected Rust results to the actual role harness

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Test Infrastructure, with Engine Suites review

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

The selected Rust verifier admitted four invalid candidate receipts and separately exposed a strict lone-CR patch refusal. An intermediate correction then rejected a genuine role-private Cargo harness after the client had passed all seven native tests.

## Repair and review

Test Infrastructure revised the verifier to check the exact role, target unit, artifact, case selection and terminal. Engine Suites independently accepted the corrected candidate `4E6D8976` and runner `B4E97148` with three inert positives and 37 refusals. The later role-private image correction was verified separately.

## Verification

The installed corrected runner produced one matching terminal each for seven client, nine server and seven incompatible-client tests. Independent review matched stdout and stderr digests, image identities and success summaries. The earlier seven native passes with wrapper failure remain a failed wrapper result. One corrected client run was used, and the original defect to last role terminal took 856.138 seconds.

## History

2026-12-29 02:05 UTC. Original verifier discrepancy reproduced. 2026-12-29 02:09 UTC. Focused candidate review passed while adoption was still pending. 2026-12-29 02:19 UTC. Closed on the actual corrected selected-role results. [WS-062](../WS-062/README.md) covers the separate handoff stall.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
