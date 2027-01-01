#[test]
fn whole_row_writes_keep_the_complete_capture_bytes() {
    // The expected bytes come from each wire call writing straight to one output.
    let mut expected = Vec::new();
    wire::header(&mut expected, identity(), &origin()).unwrap();
    let (mut last, mut written) = (0, 0);
    for sequence in sequences() {
        wire::gap(&mut expected, last, sequence - 1).unwrap();
        wire::sample(&mut expected, &record(sequence)).unwrap();
        last = sequence;
        written += 1;
    }
    let attempted = last + 2;
    wire::gap(&mut expected, last, attempted).unwrap();
    wire::end(&mut expected, attempted, written).unwrap();

    let mut writes = Writes::default();
    write_capture(
        BufWriter::with_capacity(CAPACITY, &mut writes),
        identity(),
        origin(),
        queued(Some(attempted)),
    )
    .unwrap();

    assert_eq!(writes.0.concat(), expected);
}
