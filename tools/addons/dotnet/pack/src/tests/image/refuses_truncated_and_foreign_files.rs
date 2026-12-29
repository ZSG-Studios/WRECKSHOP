#[test]
fn refuses_truncated_and_foreign_files() {
    let module = linked();
    refused(&module[..module.len() - 1], 1, "invalid linked module");
    refused(b"MZ", 1, "not a core Wasm module");
}
