#[test]
fn authored_display_steps_apply_only_at_the_exact_tick_in_order() {
    let mut binding = selected();
    for (step, tick) in [
        (DisplayStep::HidePosition, 1379),
        (DisplayStep::HideContact, 1459),
        (DisplayStep::Restore, 1539),
    ] {
        let transition = DisplayTransition { step, tick };
        binding.stage(transition, tick - 1).unwrap();
        assert_eq!(binding.take_due(tick - 1), None);
        assert_eq!(binding.take_due(tick), Some(transition));
        binding.applied(transition);
        assert_eq!(binding.observed, DisplayObservation::Applied(transition));
    }
}
