#[test]
fn wrong_phase_duplicate_and_exclusive_boundary_are_refused() {
    let mut binding = selected();
    assert!(
        binding
            .stage(
                DisplayTransition {
                    step: DisplayStep::HideContact,
                    tick: 101
                },
                100
            )
            .is_err()
    );
    assert!(
        binding
            .stage(
                DisplayTransition {
                    step: DisplayStep::HidePosition,
                    tick: 1380
                },
                100
            )
            .is_err()
    );
    let first = DisplayTransition {
        step: DisplayStep::HidePosition,
        tick: 1200,
    };
    binding.stage(first, 100).unwrap();
    assert!(binding.stage(first, 100).is_err());
}
