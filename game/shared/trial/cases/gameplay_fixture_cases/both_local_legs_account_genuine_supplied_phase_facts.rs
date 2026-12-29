#[test]
fn both_local_legs_account_genuine_supplied_phase_facts() {
    assert_eq!(replay(Leg::Zero, T + 57), Ok(()));
    assert_eq!(replay(Leg::Impaired, T + 57), Ok(()));
}
