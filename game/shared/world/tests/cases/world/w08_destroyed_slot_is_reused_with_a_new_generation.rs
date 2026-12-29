#[test]
fn w08_destroyed_slot_is_reused_with_a_new_generation() {
    let (_, a, _, c) = after_reuse();
    assert_eq!(c.slot(), a.slot());
    assert_eq!(a.generation().get(), 1);
    assert_eq!(c.generation().get(), 2);
}
