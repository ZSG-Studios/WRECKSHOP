#[test]
fn integers_are_not_rounded_and_negative_identity_is_missing() {
    let fields = identity_fields();
    assert_eq!(number(&fields, "id"), Some(9007199254740993));
    assert_eq!(number(&fields, "negative"), None);
}
