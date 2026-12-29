#[test]
fn refuses_what_the_loader_would_refuse() {
    let bad = [
        (vec![], "1 to 32 images"),
        (vec![image("a.dll", b"MZ"); 33], "1 to 32 images"),
        (vec![image(".dll", b"MZ")], "bad assembly name"),
        (vec![image("a..dll", b"MZ")], "bad assembly name"),
        (vec![image("dir/a.dll", b"MZ")], "bad assembly name"),
        (vec![image("a.dll", b"ZM")], "not an assembly"),
    ];
    for (images, reason) in bad {
        let error = encode(&images).unwrap_err();
        assert!(error.contains(reason), "expected {reason:?}, got {error:?}");
    }
}
