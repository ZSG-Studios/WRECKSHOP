#[test]
fn w12_snapshot_holds_only_live_objects() {
    let (world, ..) = after_reuse();
    assert_eq!(
        world.snapshot(),
        Snapshot {
            world: WorldId(NonZero::<u64>::MIN),
            objects: vec![record(2, None, 2.0, 3.0), record(3, None, -4.0, 1.0)],
        }
    );
}
