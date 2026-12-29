#[test]
fn collect_order_has_a_separate_history_and_preserves_a_gap() {
    let mut trial = Fixture::<(), 1>::new(Leg::Zero, T).unwrap();
    let first = NonZeroU64::new(4);
    let third = NonZeroU64::new(12);
    assert_eq!(
        trial.record_collect(first),
        (CallbackOrder::NoneObserved, first)
    );
    trial.observation_unavailable();
    assert_eq!(
        trial.record_collect(None),
        (CallbackOrder::Observed(first.unwrap()), None)
    );
    assert_eq!(
        trial.record_collect(third),
        (CallbackOrder::Unavailable, third)
    );
    assert_eq!(
        trial.record_collect(third),
        (CallbackOrder::Observed(third.unwrap()), None)
    );
    let later = NonZeroU64::new(13);
    assert_eq!(
        trial.record_collect(later),
        (CallbackOrder::Unavailable, later)
    );
    let last = NonZeroU64::new(15);
    assert_eq!(
        trial.record_collect(last),
        (CallbackOrder::Observed(later.unwrap()), last)
    );
}
