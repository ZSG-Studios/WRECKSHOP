#[test]
fn unavailable_observation_still_dispatches_once() {
    let mut trial = Fixture::<_, 1>::new(Leg::Zero, T).unwrap();
    assert!(matches!(
        trial.at_source(T, E0, source(E0, false), |_, _, _, _| {}),
        SourceResult::Retained
    ));
    let mut count = 0;
    trial.release_due(
        T,
        |_| panic!("unexpected copy"),
        |_, item| {
            assert!(item.coordinate.is_none());
            assert_eq!(item.value, (E0, 160));
            count += 1;
        },
    );
    trial.release_due(
        T,
        |_| panic!("unexpected copy"),
        |_, _| panic!("duplicate release"),
    );
    assert_eq!(count, 1);
    assert_eq!(trial.ordinary((E1, 288), true), (E1, 288));
}
