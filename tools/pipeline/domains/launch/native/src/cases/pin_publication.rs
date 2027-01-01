use super::verify_pending_pins;

#[test]
fn pin_publication_requires_exact_pending_bytes() {
    let original = "{\"SourceInputs\":[],\"Commit\":\"fixture\"}\n";
    let expected = "810F2CF45927905356D54ACCB0CF02E15339C034C1D7A79A7EEF7ED5CE589A0D";
    verify_pending_pins(original, expected).unwrap();

    let changed = "{\"SourceInputs\":[],\"Commit\":\"changed\"}\n";
    for bytes in [changed, original.trim_end_matches('\n')] {
        let error = verify_pending_pins(bytes, expected).unwrap_err();
        assert_eq!(error.to_string(), "pending pin digest differs");
    }
    let lowercase = expected.to_ascii_lowercase();
    for digest in [&expected[..63], lowercase.as_str()] {
        let error = verify_pending_pins(original, digest).unwrap_err();
        assert_eq!(error.to_string(), "invalid expected pin digest");
    }
}
