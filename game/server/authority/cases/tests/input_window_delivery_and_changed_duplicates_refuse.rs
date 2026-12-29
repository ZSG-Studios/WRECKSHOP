#[test]
fn input_window_delivery_and_changed_duplicates_refuse() {
    let (mut a, p) = fixture(7);
    let input = InputIntent {
        epoch: 1,
        sequence: 1,
        target_tick: 2,
        action: Action::Move(1),
    };
    assert_eq!(a.enqueue(p, input, true), Err(Refusal::Delivery));
    a.enqueue(p, input, false).unwrap();
    a.enqueue(p, input, false).unwrap();
    assert_eq!(
        a.enqueue(
            p,
            InputIntent {
                action: Action::Move(-1),
                ..input
            },
            false
        ),
        Err(Refusal::ChangedDuplicate)
    );
    assert_eq!(
        a.enqueue(
            p,
            InputIntent {
                sequence: 2,
                target_tick: 18,
                ..input
            },
            false
        ),
        Err(Refusal::Window)
    );
    assert_eq!(
        a.enqueue(
            p,
            InputIntent {
                sequence: 2,
                target_tick: 1,
                ..input
            },
            false
        ),
        Err(Refusal::Late)
    );
}
