# WS-202 — Keep guest publications bound to their worker

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Tooling & Builds and Testing & Validation

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

P2 run 2CA7086B failed artifacts-current first, master 0C6909D2. The Rust movement helper rejected worker evidence. Guest records named E7C60FC9 while a subsequent combined build produced 5EFAF242. The exact failing field is Unknown. Six cases never started and P2 earned no credit.

## Repair and review

Rebind publications and worker evidence from the same generation. Native Guests supplied independent producer proof. Testing corrected a separate recovery lookup to read Sha256 from current inputs and sha256 from the historical plan. Workflow Validation was assigned that review.

## Verification

NINE-G7R1 supplied nine publications, 459 checks and worker E7C60FC9. MAIN matched all seven request, start, observation and result chains plus both terminals and release for P2G7-W 6F64AEC1. Master 3741521E, operator 637DBC29, aggregate FE366584. Artifacts-current 4BA90513, exports-built 5BE3365D, no-build-paths BD94322C, startup-catalog BF987E88 and startup-worker B64E7CD4 passed. The two WS-204 checks completed 7/7 and the 308/308 prefix.

## History

2026-12-30 — Warden closed on G7. P1G5-W 9E62C56C had zero starts and interrupted P2G5-W 440B96C8 lacked a terminal. On 2026-12-31 G10 E547D9E7 corroborated 7/7. Changed worker or export bytes require matching producer evidence and affected consumer checks again. No P3 or live credit.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md) · [WS-204](../WS-204/README.md)
