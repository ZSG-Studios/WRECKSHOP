#[test]
fn split_and_join() {
    for (frame, mut bytes) in vectors() {
        let end = bytes.len();
        bytes.extend([1, 0, 0, 0, 10]);
        for cut in 0..=bytes.len() {
            check_joined_read(&bytes, cut, &frame);
            if cut < end {
                assert_eq!(
                    read_frame(&mut &bytes[..cut]).unwrap_err().kind(),
                    io::ErrorKind::UnexpectedEof
                );
            }
        }
    }
}
