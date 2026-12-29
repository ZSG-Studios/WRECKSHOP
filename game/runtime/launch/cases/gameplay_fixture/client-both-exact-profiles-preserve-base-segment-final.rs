#[test]
fn both_exact_profiles_preserve_base_segment_final() {
    for (record, scope, native) in exact_profiles() {
        assert_eq!(admit(record, scope, native), Ok(record));
    }
}
