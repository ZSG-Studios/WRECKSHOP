#[test]
fn missing_admission_has_no_fallback() {
    let join = NativeJoin {
        old_peer: 1,
        old_epoch: 1,
        new_peer: 2,
        new_epoch: 2,
        player: 1,
    };
    let mut refs = NativeRefs::default();
    refs.record(join, 3);
    assert_eq!(refs.take(None), None);
    assert_eq!(refs.take(Some(join)), Some(3));
    assert_eq!(refs.take(Some(join)), None);
}
