#[test]
fn already_determined_coalescing_is_preserved_as_coalescing() {
    assert_eq!(
        SettledOutcome::Coalesced.ledger_outcome(),
        Outcome::Coalesced
    );
    assert_eq!(SettledOutcome::Selected.ledger_outcome(), Outcome::Selected);
    assert_eq!(SettledOutcome::Refused.ledger_outcome(), Outcome::Refused);
}
