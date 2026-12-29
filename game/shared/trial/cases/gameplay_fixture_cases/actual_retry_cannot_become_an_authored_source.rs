#[test]
fn actual_retry_cannot_become_an_authored_source() {
    let mut fixture = GameFixture::<u32, HOST_RETRY_CAPACITY>::new(Leg::Zero, T).unwrap();
    let retry = action(E0, 99, AppendKind::Retry);
    let origin = Origin {
        event: E0,
        raw: RawRef(nz(1)),
    };
    let result = fixture.at_source(
        T,
        E0,
        Source {
            value: retry,
            available_tick: T,
            origin: Some(origin),
        },
        |_, _, _: Disposition, _| panic!("retry supplied an authored decision"),
    );
    let SourceResult::Immediate(value) = result else {
        panic!("retry did not remain ordinary")
    };
    assert_eq!(value.carrier.provenance().unwrap().kind, AppendKind::Retry);
    assert_eq!(value.context, 700);
}
