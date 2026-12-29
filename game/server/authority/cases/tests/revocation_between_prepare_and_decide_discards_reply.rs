#[test]
fn revocation_between_prepare_and_decide_discards_reply() {
    let (mut a, p) = fixture(7);
    let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
    a.set_policy(SessionPolicy(0)).unwrap();
    assert!(
        a.decide(&request, request.envelope, expected(request.record), 1, 1)
            .is_err()
    );
    assert_eq!(a.players[&7].steps, 4);
}
