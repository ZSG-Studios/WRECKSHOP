#[test]
fn wrong_lead_passive_role_or_window_refuses() {
    let (scope, native, [lead, active_b, window]) = invalid_selections();
    for wrong in [lead, active_b, window] {
        assert_eq!(admit(wrong, scope, native), Err(Refusal::InvalidSelection));
    }
    // Exercise the passive-role rule even when the two scopes agree.
    let expected = Scope { passive_b: false, ..scope };
    assert_eq!(active_b.scope, expected);
    assert_eq!(admit(active_b, expected, native), Err(Refusal::InvalidSelection));
}
