#[test]
fn actual_callback_with_missing_lineage_remains_distinct() {
    let mut fixture = GameFixture::<u32, HOST_RETRY_CAPACITY>::new(Leg::Zero, T).unwrap();
    let ordinary = action(E0, 1, AppendKind::Original);
    let actual = ordinary.carrier.intent();
    let first = fixture.record_collect(
        T,
        actual,
        Some(Stamp {
            order: nz(10),
            tick: T,
        }),
        None,
    );
    assert_eq!(first.prior, CallbackOrder::NoneObserved);
    assert_eq!(first.checked_current, Some(nz(10)));
    assert!(first.release.is_err());
    let different_tick = fixture.record_collect(
        T + 1,
        actual,
        Some(Stamp {
            order: nz(11),
            tick: T,
        }),
        None,
    );
    assert_eq!(different_tick.prior, CallbackOrder::Observed(nz(10)));
    assert_eq!(different_tick.checked_current, None);
    let next = fixture.record_collect(
        T + 2,
        actual,
        Some(Stamp {
            order: nz(12),
            tick: T + 2,
        }),
        None,
    );
    assert_eq!(next.prior, CallbackOrder::Unavailable);
    assert!(fixture.finish(T + 57, |_, _, _| {}).is_err());
}
