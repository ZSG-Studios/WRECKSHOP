#[test]
fn refuses_an_oversized_bundle() {
    let mut large = vec![0; BYTE_LIMIT - 16];
    large[..2].copy_from_slice(b"MZ");
    let error = encode(&[("a.dll".to_owned(), large)]).unwrap_err();
    assert!(error.contains("guest limit"), "{error}");
}
