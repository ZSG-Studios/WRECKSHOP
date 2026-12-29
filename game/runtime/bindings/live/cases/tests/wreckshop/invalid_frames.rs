#[test]
fn invalid_frames() {
    reject_invalid_encodings();
    let mut bytes = Vec::new();
    let mut chunk = Frame::Chunk {
        instance: 2,
        bytes: vec![0; 65527],
    };
    write_frame(&mut bytes, &chunk).unwrap();
    assert_eq!(bytes.len(), 65540);
    assert_eq!(read_frame(&mut bytes.as_slice()).unwrap(), chunk);
    if let Frame::Chunk { bytes, .. } = &mut chunk {
        bytes.push(1);
    }
    assert!(write_frame(&mut bytes, &chunk).is_err());
    for length in [0, 67108865] {
        assert!(write_frame(&mut Vec::new(), &Frame::Load(Load { length, ..LOAD })).is_err());
    }
}
