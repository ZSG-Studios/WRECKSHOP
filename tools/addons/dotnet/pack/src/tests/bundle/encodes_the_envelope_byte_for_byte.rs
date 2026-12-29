#[test]
fn encodes_the_envelope_byte_for_byte() {
    let expected: &[u8] = &[
        b'W', b'R', b'K', b'D', 1, 0, 0, 0, 1, 0, 0, 0, 36, 0, 0, 0, // header
        5, 0, 0, 0, 3, 0, 0, 0, // name and image length
        b'a', b'.', b'd', b'l', b'l', 0, 0, 0, // name, padded
        b'M', b'Z', 7, 0, // image, padded
    ];
    assert_eq!(encode(&[image("a.dll", b"MZ\x07")]).unwrap(), expected);
}
