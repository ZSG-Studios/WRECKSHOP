#[test]
fn selected_success_digest_is_consumed_source() {
    use sha2::{Digest, Sha256};
    let source = "1 2 take\n2 3 right\n";
    let parsed = Script::parse_observed_source(source).unwrap();
    let expected: [u8; 32] = Sha256::digest(source.as_bytes()).into();
    assert_eq!(parsed.parsed_source_digest(), Some(expected));
}
