#[test]
#[should_panic(expected = "H11 requires a positive whole second")]
fn rejects_origin_without_a_committed_tick() {
    let _ = Run::h11(0);
}
