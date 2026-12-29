#[test]
fn duplicate_commit_and_second_prepare_do_not_repeat_movement() {
    let (mut a, p) = fixture(7);
    let request = a.prepare(p, 1, 1, 1, 750, false).unwrap();
    a.decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    assert!(
        a.decide(&request, request.envelope, expected(request.record), 1, 1)
            .is_err()
    );
    assert_eq!(
        a.prepare(p, 1, 1, 1, 750, false).unwrap_err(),
        Refusal::Busy
    );
}
