#[test]
fn w16_last_generation_retires_its_slot() {
    let mut registry = registry();
    registry.insert(record(1));
    registry.slots[0].generation = NonZero::<u32>::MAX;
    let last = registry.find(record(1).id).unwrap();
    registry.remove(last).unwrap();

    let next = registry.insert(record(2));
    assert_eq!((next.slot, next.generation.get()), (1, 1));
    assert_eq!(
        registry.resolve(last).err(),
        Some(WorldError::Stale(HandleField::Generation))
    );
}
