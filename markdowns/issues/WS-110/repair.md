# Repair

[Overview](README.md)

The installed Join arm in `game/main.rs` 757A4073 consumes the typed presenter selection and records its result after teardown. Ordinary Join retains its existing fallback. The selector is in `contact_denial_startup.rs` EF3F8964. A newer registered case, contact-denial-decoded-originals-select-typed-presenters, exercises the decoded original selection. That is narrower than invoking the production Join dispatch through real delivery. The independent review and matching current passing result for the exact installed entry are Unknown.

## Dated record

- 2027-01-01. Mapped the remaining proof to the existing ContactDenial row 7 with independent matching for each issue. No closure is recorded.

Prior register details

FIXED, UNPROVED. `game/main.rs` calls the typed supplier and records after teardown. Run the six `native-rust-client-inline/contact-denial-*` cases. `take_presenter_selection` and the Join arm have no test; delivery needs the game.

## Source changes

Applied: `game/main.rs` 757A4073 selects the typed presenter before the normal Join fallback. `game/runtime/launch/contact_denial_startup.rs` EF3F8964 supplies the selector. The decoded-original case is declared in `tools/tests/suites/native-rust-client-inline/suite.json`. The branch keeps selected launch behavior explicit. The preimage of the original Join repair is Unknown.
