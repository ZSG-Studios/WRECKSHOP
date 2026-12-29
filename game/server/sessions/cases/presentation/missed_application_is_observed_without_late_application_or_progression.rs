#[test]
fn missed_application_is_observed_without_late_application_or_progression() {
    let mut binding = selected();
    let first = DisplayTransition {
        step: DisplayStep::HidePosition,
        tick: 1200,
    };
    binding.stage(first, 1100).unwrap();
    assert_eq!(binding.take_due(1201), None);
    assert_eq!(binding.observed, DisplayObservation::Missed(first));
    assert!(
        binding
            .stage(
                DisplayTransition {
                    step: DisplayStep::HideContact,
                    tick: 1202
                },
                1201
            )
            .is_err()
    );
}
