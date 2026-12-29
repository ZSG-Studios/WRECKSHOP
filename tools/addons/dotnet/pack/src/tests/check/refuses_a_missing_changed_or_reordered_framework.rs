#[test]
fn refuses_a_missing_changed_or_reordered_framework() {
    // One assembly left out, one byte changed and two swapped.
    for segment in [&b"onethree"[..], b"onetwothreE", b"twoonethree"] {
        let module = Module {
            segment: segment.to_vec(),
            ..Module::default()
        };
        refused(&module.bytes(), "framework segment");
    }
}
