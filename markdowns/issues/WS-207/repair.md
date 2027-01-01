# Repair

[Overview](README.md)

2026-12-31 — Place the Cargo configuration in the isolated source tree before startup takes its snapshot. Keep the intended failed-receipt check unchanged. Copying the world fixture manifest does not supply this input.

## Original failure

P1G9R1-W C84FB1E4 failed receipt-refused-startup 2ACAE0CC, master 7F0A0515. The isolated source lacked .cargo/config.toml before the intended failed receipt. Layout committed 20/20 while discovery committed none of its 44 earlier observations.

## Applied changes

Applied in `tools/pipeline/domains/verification/discovery/sandbox.lua` (63A02B2E). The startup branch includes `.cargo/config.toml` in its checkout list at lines 64–67. After checkout, lines 96–101 require a regular, unlinked copy and compare its SHA-256 with the source. This makes an absent or changed copy a setup error before evaluating the intended refusal. The immediate preimage digest is Unknown. The later difference in `tools/pipeline/domains/build/target_cargo.lua` was outside the fixture repair.
