# WS-204 — Bind the C# adapter reference and consumer inputs

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Testing Infrastructure and Managed Runtime

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

P2G6R2-W B211B4AB failed adapter-bytes 6C29938E, master AA9F8A8E. Reference 5AF0B7BA expected D929946D for dotnet.wasm. The published adapter was 5F4BB426 while payload E1C52BDA still matched. Five prior observations were uncommitted and validator-refuses never started.

## Repair and review

The consumer reference was reconciled to the producer bytes. Collector 956B5E14 included inventory.json and consumers.json for full and focused built checks and inventory.json for history. Reviewed references were 7CA02E7D and 09BCAC51. Toolchains was assigned pin review. MAIN checked the ordinary receipt chain.

## Verification

G7 P1 registered-sources D247C192 on B5C4D3CC covered matching, missing and changed inputs and separated history. This superseded interim control 8165AF20. P2G7-W 6F64AEC1 passed adapter-bytes FCC14114 and validator-refuses 33DC6664, completing 7/7 and 308/308 with WS-202. Master 3741521E, operator 637DBC29, aggregate FE366584.

## History

2026-12-30 — Warden closed on G7. G10 E547D9E7 corroborated 7/7 on 2026-12-31. Adapter or reference changes require renewed producer comparison and affected consumer checks. The separate P3 pack and dedicated checks were outside this closure.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md) · [WS-202](../WS-202/README.md)
