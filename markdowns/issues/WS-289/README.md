# WS-289 — Share duplicated client and worker bindings assertions

[Issue register](../../issues.md)

**Stage** Stage 1

**State** Review

**Owner** Creators · SDK & Bindings

**Next** J19 independently reviews the installed bindings test files. After MAIN releases the exact inputs, verify the seven binding selectors in each native harness.

## Finding

The client and worker bindings harnesses carried seven byte-identical test body pairs in separate package-specific files. The duplicate assertions could drift between harnesses. The package-specific files and test declarations are required by the existing source validator and registrations.

## Repair and review

Against main `eb71d7399093866ad031a41db1519c8a158bf0cc`, J15 moved six repeated assertion bodies to private helpers in `game/runtime/bindings/live/tests.rs`. Each package retains its own physical test and calls the shared helper in its own binary. The short movement-session-vectors bodies remain separate. No production binding, selector, feature or registry change was made. Static author readback matched all 14 registration paths and confirmed that the six moved bodies retained their assertion text. J19 independent review is pending.

## Verification

No compilation or execution has been recorded for these edited files. After independent source review and the exact MAIN release, check all seven existing bindings selectors in both `native-rust-client-inline` and `native-rust-worker-check`. Match the resulting filters, source pins, completed results and exits to each actual binary. Reconcile the affected guest receipts that pin the bindings directory.

## History

- 2027-01-01 · C22 source audit identified seven identical body pairs and confirmed separate package-specific file requirements.
- 2027-01-01 · J15 integrated the six-pair C24 consolidation on the named main revision and released the exact source scope for J19 review.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
