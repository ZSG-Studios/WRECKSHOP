#[test]
fn excess_links_never_displace_an_accepted_ticket() {
    let (mut app, endpoint) = host();
    let joined = app.world_mut().spawn((LinkOf { endpoint }, RemoteId(PeerId::Netcode(1)), Connected)).id();
    let early = app.world_mut().spawn(LinkOf { endpoint }).id();
    app.update();
    advance(&mut app, 1);
    let flood: Vec<_> = (0..LINKS * 2)
        .map(|_| app.world_mut().spawn(LinkOf { endpoint }).id())
        .collect();
    let player = app.world_mut().spawn((LinkOf { endpoint }, Connecting)).id();

    app.update();

    let open = |link: &Entity| app.world().get_entity(*link).is_ok();
    // The player came last and is kept. The early link is older than the flood.
    assert!([joined, early, player].iter().all(open));
    // The joined link does not count towards the limit.
    assert_eq!(flood.iter().filter(|link| open(link)).count(), LINKS - 2);
}
