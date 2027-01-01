# WS-110 — Route the selected native Join through the ContactDenial presenter

[Issue register](../../issues.md)

**Stage** Stage 1
**State** Pending live verification
**Owner** Client
**Next** After reviewed setup and exact row 7 release, verify the original selected Join and post-teardown presenter return through the closed-stream consumer.

## Finding

The native Join branch still always uses default startup, so it cannot consume the explicit ordinary contact presenter selection and record its result after teardown.

## Repair and review

The installed Join arm in `game/main.rs` 757A4073 consumes the typed presenter selection and records its result after teardown. Ordinary Join retains its existing fallback. The selector is in `contact_denial_startup.rs` EF3F8964. A newer registered case, contact-denial-decoded-originals-select-typed-presenters, exercises the decoded original selection. That is narrower than invoking the production Join dispatch through real delivery. The independent review and matching current passing result for the exact installed entry are Unknown.

## Verification

G2C A/1 passed all six ContactDenial scope and refusal controls and the decoded-original typed selector on matching current source. The remaining check is actual selected Join delivery after teardown on a reviewed, released ContactDenial original.

## History

- 2027-01-01. G2C receipt reconciliation matched original passing leaves to the installed source. Historical results and outstanding original role evidence remain in [Verification](verification.md).

- 2027-01-01. Mapped the remaining proof to the existing ContactDenial row 7 with independent matching for each issue. No closure is recorded.

Prior register details

FIXED, UNPROVED. `game/main.rs` calls the typed supplier and records after teardown. Run the six `native-rust-client-inline/contact-denial-*` cases. `take_presenter_selection` and the Join arm have no test; delivery needs the game.

[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)
