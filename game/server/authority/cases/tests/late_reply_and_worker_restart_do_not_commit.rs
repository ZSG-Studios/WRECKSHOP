#[test]
fn late_reply_and_worker_restart_do_not_commit() {
    for (now, incarnation) in [(2, 1), (1, 2)] {
        let (mut a, p) = fixture(7);
        let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
        assert_eq!(
            a.decide(
                &request,
                request.envelope,
                expected(request.record),
                now,
                incarnation
            )
            .unwrap_err(),
            Refusal::Expired
        );
        assert_eq!(a.players[&7].steps, 4);
    }
}
