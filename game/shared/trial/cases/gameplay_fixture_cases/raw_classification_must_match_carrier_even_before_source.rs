#[test]
fn raw_classification_must_match_carrier_even_before_source() {
    let mut fixture = GameFixture::<u32, HOST_RETRY_CAPACITY>::new(Leg::Zero, T).unwrap();
    let retry = action(E0, 99, AppendKind::Retry);
    assert_eq!(
        fixture
            .observe(
                Stamp {
                    order: nz(1),
                    tick: T
                },
                &retry,
                Fact::Raw(Arrival {
                    event: E0,
                    raw: RawRef(nz(1)),
                    kind: ArrivalKind::Original,
                })
            )
            .err(),
        Some(Gap::UnexpectedKey)
    );
}
