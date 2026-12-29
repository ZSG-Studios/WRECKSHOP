/// Control: a guest that keeps its own counter looks right until it is rebuilt.
/// Then it starts again at 5 although the checkpoint says 6.
#[test]
fn k1_control_a_counter_kept_in_the_guest_is_lost_on_rebuild() {
    assert_eq!(
        replies(FROM_ITSELF),
        (
            TRAPPED,
            [
                [48, 2, 7, 3, 11, 7, MINUS_1, 750, 5, 2, 1, 0],
                [48, 2, 7, 3, 12, 7, MINUS_1, 750, 6, 3, 1, 0],
                [48, 2, 7, 4, 1, 7, MINUS_1, 750, 5, 4, 1, 0],
            ]
        )
    );
}
