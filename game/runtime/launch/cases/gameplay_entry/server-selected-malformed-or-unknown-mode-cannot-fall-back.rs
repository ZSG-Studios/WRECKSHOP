#[test]
fn selected_malformed_or_unknown_mode_cannot_fall_back() {
    assert_refused(&[OsString::from("--gameplay-fixture")]);
    let args = ["--gameplay-fixture", "wrong", "Host", "--", "--catalog"].map(OsString::from);
    assert_refused(&args);
}
