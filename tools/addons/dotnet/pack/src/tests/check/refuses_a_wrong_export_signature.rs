#[test]
fn refuses_a_wrong_export_signature() {
    let mut module = Module::default();
    module.exports[3].1 = 1;
    refused(&module.bytes(), "wrong signature for export wreck_buffer");
}
