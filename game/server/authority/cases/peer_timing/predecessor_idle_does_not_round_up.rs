#[test]
fn predecessor_idle_does_not_round_up() {
    assert_eq!(
        native_idle_millis(f64::from_bits(12_f64.to_bits() - 1), 2.0),
        Some(9999)
    );
}
