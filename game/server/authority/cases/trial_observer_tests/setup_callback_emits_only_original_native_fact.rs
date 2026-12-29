#[test]
fn setup_callback_emits_only_original_native_fact() {
    let value = ReceivedInput {
        peer: Entity::PLACEHOLDER,
        reliable: true,
        input: InputIntent {
            action: Action::Take,
            sequence: 1,
            ..intent()
        },
    };
    let source = CollectedInput {
        action: Action::Take,
        input_sequence: 1,
        ..raw()
    };
    let AuthorityFact::HostInputCollected {
        peer,
        epoch,
        input_sequence,
        target_tick,
        collected_tick,
        source: actual,
    } = observe_setup_collect(&value, T, Some(source))
    else {
        panic!("setup acquired a trial callback")
    };
    assert_eq!(peer, value.peer);
    assert_eq!(epoch, value.input.epoch);
    assert_eq!(input_sequence, 1);
    assert_eq!(target_tick, value.input.target_tick);
    assert_eq!(collected_tick, T);
    assert_eq!(actual, Some(source));
    assert!(matches!(
        observe_setup_collect(&value, T, None),
        AuthorityFact::HostInputCollected { source: None, .. }
    ));
}
