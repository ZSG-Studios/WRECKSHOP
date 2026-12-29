#[test]
fn eligibility_and_targets_keep_the_original_coordinates() {
    let coordinates = [E0, E1, E2, E3, E4].map(|event| {
        (
            event.source_offset(),
            event.eligibility_offset(),
            event.target_offset(),
        )
    });
    assert_eq!(
        coordinates,
        [
            (0, -4, 12),
            (1, -3, 13),
            (2, -2, 14),
            (3, -1, 15),
            (4, 0, 16)
        ]
    );
}
