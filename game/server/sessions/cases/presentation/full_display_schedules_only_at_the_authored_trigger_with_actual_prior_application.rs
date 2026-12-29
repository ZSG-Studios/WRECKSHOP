#[test]
fn full_display_schedules_only_at_the_authored_trigger_with_actual_prior_application() {
    let first = DisplayTransition {
        step: DisplayStep::HidePosition,
        tick: 1251,
    };
    assert_eq!(
        plan_transition(
            DisplayStep::HidePosition,
            1250,
            1280,
            1249,
            None,
            DisplayObservation::NoTransition
        ),
        Ok(None)
    );
    assert_eq!(
        plan_transition(
            DisplayStep::HidePosition,
            1250,
            1280,
            1250,
            None,
            DisplayObservation::NoTransition
        ),
        Ok(Some(first))
    );
    assert!(
        plan_transition(
            DisplayStep::HidePosition,
            1250,
            1280,
            1251,
            None,
            DisplayObservation::NoTransition
        )
        .is_err()
    );
    assert!(
        plan_transition(
            DisplayStep::HidePosition,
            1279,
            1280,
            1279,
            None,
            DisplayObservation::NoTransition
        )
        .is_err()
    );
    assert!(
        plan_transition(
            DisplayStep::HideContact,
            1320,
            1360,
            1320,
            Some(first),
            DisplayObservation::Missed(first)
        )
        .is_err()
    );
    assert_eq!(
        plan_transition(
            DisplayStep::HideContact,
            1320,
            1360,
            1320,
            Some(first),
            DisplayObservation::Applied(first)
        ),
        Ok(Some(DisplayTransition {
            step: DisplayStep::HideContact,
            tick: 1321,
        }))
    );
}
