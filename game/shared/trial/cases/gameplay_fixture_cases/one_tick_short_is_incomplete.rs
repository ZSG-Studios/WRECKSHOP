#[test]
fn one_tick_short_is_incomplete() {
    assert!(replay(Leg::Impaired, T + 56).is_err());
}
