#[test]
fn refuses_a_missing_export() {
    let mut module = Module::default();
    module.exports.pop();
    refused(&module.bytes(), "missing export wreck_managed_ticks");
}
