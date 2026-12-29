#[test]
fn independent_native_fact_is_required() {
    let (scope, mut native, record) = fixture();
    native.byte_offset += 1;
    assert_eq!(admit(record, scope, native), Err(Refusal::InvalidSelection));
}
