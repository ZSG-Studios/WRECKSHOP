#[test]
fn bounded_queue_and_counter_overflow_fail_closed() {
    let (mut a, p) = fixture(7);
    for sequence in 1..=QUEUE as u64 {
        a.enqueue(
            p,
            InputIntent {
                epoch: 1,
                sequence,
                target_tick: 2,
                action: Action::Move(1),
            },
            false,
        )
        .unwrap();
    }
    assert_eq!(
        a.enqueue(
            p,
            InputIntent {
                epoch: 1,
                sequence: 65,
                target_tick: 2,
                action: Action::Move(1)
            },
            false
        ),
        Err(Refusal::Limit)
    );
    a.players.get_mut(&7).unwrap().steps = u32::MAX;
    assert_eq!(
        a.prepare(p, 1, 1, 1, 750, false).unwrap_err(),
        Refusal::Overflow
    );
}
