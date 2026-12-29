#[test]
fn refuses_an_extra_export() {
    let mut module = Module::default();
    module.exports.push(("copy_passive", 0));
    refused(&module.bytes(), "unexpected export copy_passive");
}
