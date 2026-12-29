#[test]
fn escapes_a_name_from_the_input() {
    let mut module = Module::default();
    module.exports.push(("a\n\u{1b}b", 0));
    let error = image(&module.bytes(), FRAMEWORK).unwrap_err();
    assert_eq!(error, r"unexpected export a\n\u{1b}b");
}
