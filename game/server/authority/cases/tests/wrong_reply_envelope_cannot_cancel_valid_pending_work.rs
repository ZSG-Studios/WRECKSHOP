#[test]
fn wrong_reply_envelope_cannot_cancel_valid_pending_work() {
    let (mut a, p) = fixture(7);
    let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
    let wrong = Envelope {
        session: 2,
        ..request.envelope
    };
    assert_eq!(
        a.decide(&request, wrong, expected(request.record), 1, 1)
            .unwrap_err(),
        Refusal::Stale
    );
    a.decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
}
