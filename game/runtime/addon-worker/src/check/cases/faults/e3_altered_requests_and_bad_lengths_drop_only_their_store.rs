#[test]
fn e3_altered_requests_and_bad_lengths_drop_only_their_store() {
    let runtime = Runtime::new().unwrap();
    let module = compile(&runtime, GUEST);
    for (mode, expected) in [
        (4, Fault::AlteredRequest),
        (5, Fault::AlteredRequest),
        (6, Fault::BadLength(47)),
        (7, Fault::BadLength(49)),
    ] {
        let [a, b, faulted] = three(&runtime, &module);
        assert_eq!(fault(faulted, mode), expected);
        assert_eq!(runtime.live_guests(), 2);
        accept(a, 3, 2);
        accept(b, 3, 2);
    }
}
