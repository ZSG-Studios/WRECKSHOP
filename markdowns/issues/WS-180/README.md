# WS-180 — Remove the unresolved Luau reactor import

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Closed

**Owner** Script Runtimes; Native Guests

**Closed UTC** 2026-12-30

**Archive UTC** 2026-12-30

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)

## Finding

The original Luau module linked, but its worker failed before completing because the module requested an unresolved `poll_oneoff` import.

## Repair and review

Script Runtimes corrected Luau linkage and Native Guests integrated the Luau-only change. Toolchains independently reviewed compiler adapter `D44BAB2E` and Luau adapter `E621CE1F`. Worker Recovery reviewed the interface contract. The final module removed the extra import, added no imports, and retained the public exports.

## Verification

Windows nine-guest matrix `44022D17` passed 9/9. Luau receipt `0D302CB5` passed all 51 registered ABI cases with same-run worker receipt `AE9EF02B`. Toolchains verified the emitted module and Warden closed the registered Luau scope. The original worker failure `9060CE40` remains. Trigger for recheck: changes to Luau linkage, the resulting import/export shape or the worker interface require a matching rebuilt module and the Luau checks.

## History

- 2026-12-30 — Original Luau worker refusal was retained. The guest-side correction passed and MAIN recorded independent closure.
