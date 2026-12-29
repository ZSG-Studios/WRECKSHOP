#[test]
fn impaired_release_order_and_copies_use_one_queue() {
    let mut game = selected(Leg::Impaired);
    let mut inputs = Messages::default();
    let mut source = TrialLedger::new();
    let mut released = Vec::new();
    let events = [
        EventId::E0,
        EventId::E1,
        EventId::E2,
        EventId::E3,
        EventId::E4,
    ];
    for offset in 0..=57u64 {
        let tick = T + offset;
        let event = events.get(offset as usize).copied();
        if let Some(id) = event {
            let i = id.source_offset();
            let value = input(i);
            let root = source.form_result(i, value, tick - 4).unwrap();
            let actual = source.begin(value, Some(root), AppendKind::Original);
            inputs.write(decoded(
                GameplayInput::Motion(AppendKind::Original, actual),
                false,
            ));
        }
        game.apply(&mut inputs, tick, tick - 1, |_| Some(7), |_| {});
        while let Some(call) = game.pop() {
            released.push((offset, call.ordinary().input.sequence));
        }
    }
    assert_eq!(released, [(5, 3), (5, 5), (6, 3), (7, 2), (8, 2), (13, 6)]);
    assert_eq!(game.raw, 5);
    // No Collect or outcome observed, so this cannot prove closure.
    assert!(game.finish(T + 57, |_, _, _| panic!()).is_err());
}
