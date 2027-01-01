# WS-050 — Pending capture retains stale approved source pins

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Closed
**Owner** Workflow Tooling

**Closed UTC** 2026-12-29

**Archive UTC** 2026-12-29

## Finding

A workflow source handback omitted the exact changed bytes from the next pending capture binding. The PK36 preflight correctly refused the stale approved identity `9DA378BEC7BEFFB9B698C07709F1ADD4BF4C6D20BDDB34A06DBFB03FEAAFE63F` at 02:48:19.466569 UTC, before any invocation.

## Repair and review

The workflow guide now requires actual source postimages to reach pending consumers before approval. MAIN explicitly rebound PK36 at 02:49 UTC to source `E9C1A34D34E14339BFAD45373281D4D522A73C1973A9A3FF43E452019278CEAF`, with 156 source inputs and 16 staged files. The stale refusal and original role-publication evidence were retained separately.

## Verification

The single rebound data-only capture reached its released terminal at 02:50:28.525515 UTC, with before and after source identities matching. Warden independently verified the original zero-invocation refusal, exact rebound input identity, and released capture. This result establishes the corrected binding for that job. It supplies no general latency guarantee.

## History

- 2026-12-29 02:52:27 UTC. Warden closed at corrected authoritative-binding scope. The measured original-refusal-to-terminal duration was 129.058946 seconds, 9.059 seconds over target. Earlier comparison and timing evidence retains its own scope.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
