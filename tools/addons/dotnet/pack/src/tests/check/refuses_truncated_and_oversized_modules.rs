#[test]
fn refuses_truncated_and_oversized_modules() {
    let module = Module::default().bytes();
    refused(&module[..module.len() - 1], "invalid module");
    refused(&vec![0; IMAGE_LIMIT + 1], "exceeds");
}
