#[test]
fn w13_restore_uses_a_new_epoch() {
    let (world, a, b, c) = after_reuse();
    let snapshot = world.snapshot();
    let mut restored = ObjectWorld::restore(&snapshot, Realm::Server).unwrap();
    restored.update();

    let new_b = restored.resolve(id(2)).unwrap();
    let new_c = restored.resolve(id(3)).unwrap();
    assert_eq!(position(restored.pose(new_b).unwrap()), [2.0, 3.0, 0.0]);
    assert_eq!(position(restored.pose(new_c).unwrap()), [-4.0, 1.0, 0.0]);
    assert_eq!(restored.resolve(id(1)), Err(WorldError::UnknownId(id(1))));
    assert!(restored.events().is_empty());
    assert_eq!(restored.snapshot(), snapshot);

    // A's first handle and the new B share slot and generation. Only the epoch differs.
    assert_eq!(
        (new_b.slot(), new_b.generation()),
        (a.slot(), a.generation())
    );
    for old in [a, b, c] {
        assert_eq!(
            restored.pose(old),
            Err(WorldError::Stale(HandleField::Epoch))
        );
        assert_eq!(
            restored.destroy(old),
            Err(WorldError::Stale(HandleField::Epoch))
        );
    }
}
