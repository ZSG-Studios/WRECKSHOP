#[test]
fn ordinary_arguments_do_not_touch_managed_files() {
    assert_ordinary(&[]);
    assert_ordinary(&[OsString::from("--catalog")]);
}
