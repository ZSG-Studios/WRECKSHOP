#[test]
fn mask_five_matches_independent_v9_wire_positions() {
    let (mut a, p) = fixture(5);
    let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
    let reply = [48, 2, 1, 1, 1, 5, u32::MAX, 0, 5, 2, 1, 0];
    let result = a.decide(&request, request.envelope, reply, 1, 1).unwrap();
    assert_eq!(result.next_x_mm, 740);
}
