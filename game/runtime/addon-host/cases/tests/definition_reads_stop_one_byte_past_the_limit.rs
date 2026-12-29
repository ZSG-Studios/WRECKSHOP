#[test]
fn definition_reads_stop_one_byte_past_the_limit() {
    // A finite source, so an unbounded read fails here instead of never ending.
    let mut input = io::repeat(b'#').take(131_072);
    assert_eq!(
        read_limited(&mut input, "large.toml").unwrap_err(),
        "large.toml exceeds size limit"
    );
    assert_eq!(131_072 - input.limit(), 65_537);
}
