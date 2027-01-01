# WS-200 — Copy the pack manifest into the world fixture

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Testing Infrastructure

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

## Finding

Discovery stopped at case 46 in P1W6-W (F9572F7D). The outer snapshot listed the .NET pack manifest, but the nested world fixture lacked tools/addons/dotnet/pack/Cargo.toml. The snapshot read failed before the intended provider refusal. Layout passed 20/20. Discovery committed none of its 45 earlier observations.

## Repair and review

The sandbox change 69D0E875 copied the manifest into ordinary and isolated slot fixtures. Engine Suites independently checked the missing physical input and preservation of the provider refusal and 35/0 assertions.

## Verification

D4 (80F6E1AC) verified the expected nested refusal. In Windows P1W10-W, receipt-refused-world passed as CC07B79E. Run B96332E5 on EE35FC36 completed 300/300 in order, master 8D9C3B24, plan 1E6F1BFE, operator B812835D, aggregate 98A6E42F. Both exits were zero and postflight was clean.

## History

2026-12-30 — Warden closed after the full pass. The failed case 25A9B7DA and nested F412E520 remain failures. Changes to world fixture copying require a fresh refusal check and affected P1 evidence. Startup copying has its own record in WS-207.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md) · [WS-207](../WS-207/README.md)
