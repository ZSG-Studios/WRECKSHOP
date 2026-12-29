#[test]
fn disabling_the_kinematic_static_pair_prevents_both_edges() {
    let (_, _, peak) = crossings(2, false, true);
    assert_eq!(peak, 0);
}
