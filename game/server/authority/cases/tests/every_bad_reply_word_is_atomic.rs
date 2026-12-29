#[test]
fn every_bad_reply_word_is_atomic() {
    for word in 0..12 {
        let (mut a, p) = fixture(7);
        let request = a.prepare(p, 1, 1, 1, 750, true).unwrap();
        let mut reply = expected(request.record);
        reply[word] ^= 1;
        let before = (
            a.players[&7].steps,
            a.players[&7].hits,
            a.revision,
            a.position,
            a.owner,
        );
        assert_eq!(
            a.decide(&request, request.envelope, reply, 1, 1)
                .unwrap_err(),
            Refusal::Reply
        );
        assert_eq!(
            (
                a.players[&7].steps,
                a.players[&7].hits,
                a.revision,
                a.position,
                a.owner
            ),
            before
        );
    }
}
