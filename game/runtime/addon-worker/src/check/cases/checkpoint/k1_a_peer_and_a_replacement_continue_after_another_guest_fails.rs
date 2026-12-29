#[test]
fn k1_a_peer_and_a_replacement_continue_after_another_guest_fails() {
    assert_eq!(
        replies(FROM_REQUEST),
        (
            TRAPPED,
            [
                [48, 2, 7, 3, 11, 7, MINUS_1, 750, 5, 2, 1, 0],
                [48, 2, 7, 3, 12, 7, MINUS_1, 750, 6, 3, 1, 0],
                [48, 2, 7, 4, 1, 7, MINUS_1, 750, 7, 4, 1, 0],
            ]
        )
    );
}
