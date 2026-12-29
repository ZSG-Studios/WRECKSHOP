#[test]
fn missing_observation_does_not_suppress_authored_release() {
    let mut host = HostTrial::new(Leg::Zero, 1000).unwrap();
    let action = unpaired();
    let expected = *action.carrier.intent();
    let raw = host.record_raw(action, None, 999, None, None, &mut |_| {});
    assert!(matches!(
        host.at_source(EventId::E0, 1000, raw, || None, &mut |_| {}),
        SourceResult::Retained
    ));
    let mut count = 0;
    host.release_due(
        1000,
        || None,
        &mut |_| {},
        |_, release, _| {
            count += 1;
            assert!(release.witnessed.is_none());
            assert_eq!(*release.into_ordinary().carrier.intent(), expected);
        },
    );
    assert_eq!(count, 1);
    assert!(host.finish(1057, |_, _, _| {}).is_err());
}
