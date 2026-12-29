#[test]
fn control_is_stable_order_and_missing_movement_is_neutral() {
    let mut a = Authority::new(SessionPolicy(7));
    let p = Entity::PLACEHOLDER;
    a.admit(p, 9, &auth(7, 9)).unwrap();
    a.enqueue(
        p,
        InputIntent {
            epoch: 1,
            sequence: 2,
            target_tick: 1,
            action: Action::Move(1),
        },
        false,
    )
    .unwrap();
    a.enqueue(
        p,
        InputIntent {
            epoch: 1,
            sequence: 1,
            target_tick: 1,
            action: Action::Take,
        },
        true,
    )
    .unwrap();
    a.collect(1).unwrap();
    assert_eq!(a.owner(), Some(7));
    assert_eq!(a.intents[&7], 1);
    a.collect(2).unwrap();
    let request = a.prepare(p, 1, 1, 1, 0, false).unwrap();
    assert_eq!(request.record[7], 0);
}
