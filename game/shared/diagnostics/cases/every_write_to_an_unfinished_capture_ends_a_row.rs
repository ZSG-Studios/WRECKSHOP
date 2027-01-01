#[test]
fn every_write_to_an_unfinished_capture_ends_a_row() {
    let mut writes = Writes::default();
    write_capture(
        BufWriter::with_capacity(CAPACITY, &mut writes),
        identity(),
        origin(),
        queued(None),
    )
    .unwrap();

    assert!(writes.0.concat().len() > 3 * 8192, "too few rows reached the output");
    for write in &writes.0 {
        assert_eq!(write.last(), Some(&b'\n'), "a write ended inside a row");
        for line in std::str::from_utf8(write).unwrap().lines() {
            assert!(
                line.starts_with("{\"kind\":") && line.ends_with('}'),
                "a write held part of a row: {line}"
            );
        }
    }
}
