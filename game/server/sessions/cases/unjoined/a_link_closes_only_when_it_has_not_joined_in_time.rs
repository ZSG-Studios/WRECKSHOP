#[test]
fn a_link_closes_only_when_it_has_not_joined_in_time() {
    let (mut app, endpoint) = host();
    let world = app.world_mut();
    let silent = world.spawn(LinkOf { endpoint }).id();
    let slow = world.spawn((LinkOf { endpoint }, Connecting)).id();
    let joined = world.spawn((LinkOf { endpoint }, RemoteId(PeerId::Netcode(1)), Connected)).id();
    let leaving = world.spawn((LinkOf { endpoint }, Disconnecting)).id();
    let open = |app: &App| {
        [silent, slow, joined, leaving].map(|link| app.world().get_entity(link).is_ok())
    };

    app.update();
    advance(&mut app, JOIN_TIME.as_secs() - 1);
    assert_eq!(open(&app), [true; 4]);
    // The slow one joins in its last second.
    app.world_mut().entity_mut(slow).insert((RemoteId(PeerId::Netcode(2)), Connected));
    advance(&mut app, 1);
    assert_eq!(open(&app), [false, true, true, true]);
    advance(&mut app, 3600);
    assert_eq!(open(&app), [false, true, true, true]);
}
