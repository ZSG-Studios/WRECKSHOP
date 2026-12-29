#[test]
fn w14_invalid_snapshot_is_refused() {
    let cases = [
        (
            vec![record(2, None, 0.0, 0.0), record(2, None, 1.0, 0.0)],
            SnapshotError::DuplicateId(id(2)),
        ),
        (
            vec![record(2, Some(9), 0.0, 0.0)],
            SnapshotError::MissingParent {
                child: id(2),
                parent: id(9),
            },
        ),
        (
            vec![record(2, Some(3), 0.0, 0.0), record(3, Some(2), 0.0, 0.0)],
            SnapshotError::Cycle(id(2)),
        ),
        (
            vec![record(2, None, f32::INFINITY, 0.0)],
            SnapshotError::InvalidTransform(id(2)),
        ),
    ];
    for (objects, expected) in cases {
        let snapshot = Snapshot {
            world: WorldId(NonZero::<u64>::MIN),
            objects,
        };
        assert_eq!(
            ObjectWorld::restore(&snapshot, Realm::Server).err(),
            Some(WorldError::InvalidSnapshot(expected))
        );
    }
}
