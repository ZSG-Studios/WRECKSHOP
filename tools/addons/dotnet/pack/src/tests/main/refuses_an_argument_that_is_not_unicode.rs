#[test]
fn refuses_an_argument_that_is_not_unicode() {
    let good = OsString::from("image");
    assert_eq!(arguments([good.clone()].into_iter()).unwrap(), ["image"]);
    let error = arguments([good, not_unicode()].into_iter()).unwrap_err();
    assert!(error.starts_with("argument is not Unicode: a"), "{error}");
}
