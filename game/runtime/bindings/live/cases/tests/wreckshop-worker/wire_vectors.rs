#[test]
fn wire_vectors() {
    for (frame, expected) in vectors() {
        let mut bytes = Vec::new();
        write_frame(&mut bytes, &frame).unwrap();
        assert_eq!(bytes, expected);
        let mut input = expected.as_slice();
        assert_eq!(read_frame(&mut input).unwrap(), frame);
        assert!(input.is_empty());
    }
}
