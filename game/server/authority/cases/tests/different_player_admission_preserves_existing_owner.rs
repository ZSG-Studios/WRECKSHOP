#[test]
fn different_player_admission_preserves_existing_owner() {
    let (mut a, p) = fixture(7);
    let original = a.identity(p).unwrap();
    let request = a.prepare(p, 1, 1, 1, 750, false).unwrap();
    let player = a.players[&7];
    let revision = a.revision();
    let mut world = World::new();
    let other = world.spawn_empty().id();
    let admitted = a.admit(other, 10, &auth(8, 10)).unwrap();
    assert_eq!(admitted.player, 8);
    assert_eq!(admitted.replaced_attempt, None);
    assert_eq!(a.identity(p), Some(original));
    assert_eq!(a.owner(), Some(7));
    assert_eq!(a.revision(), revision);
    assert_eq!(a.players[&7].steps, player.steps);
    assert_eq!(a.players[&7].hits, player.hits);
    assert_eq!(a.players[&7].generation, player.generation);
    assert_eq!(a.pending.as_ref(), Some(&request));
    let commit = a
        .decide(&request, request.envelope, expected(request.record), 1, 1)
        .unwrap();
    assert_eq!(commit.player, 7);
    assert_eq!(a.players[&7].steps, player.steps + 1);
    assert_eq!(a.players[&8].steps, 0);
    assert_eq!(a.owner(), Some(7));
    // No product display-name field exists here; this is not a same-name claim.
}
