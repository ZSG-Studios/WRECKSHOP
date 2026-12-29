#[test]
fn unavailable_raw_keeps_actual_owned_input_and_callback() {
    let mut host = HostTrial::new(Leg::Zero, 1000).unwrap();
    let mut rows = Vec::new();
    let original = unpaired();
    let expected = *original.carrier.intent();
    let raw = host.record_raw(
        original,
        NonZeroU64::new(11),
        999,
        Some(8),
        None,
        &mut |row| rows.push(row),
    );
    assert!(matches!(
        rows.as_slice(),
        [AuthorityFact::GameplayTrial(GameplayTrialFact {
            observation: TrialObservation::RawArrival {
                provenance: None,
                ..
            },
            ..
        })]
    ));
    let callback = host.record_collect(
        CallbackValue::Immediate(raw.ordinary_value()),
        1012,
        None,
        None,
    );
    assert!(matches!(callback, AuthorityFact::GameplayTrialCollected(_)));
    assert_eq!(*raw.into_ordinary().carrier.intent(), expected);
}
