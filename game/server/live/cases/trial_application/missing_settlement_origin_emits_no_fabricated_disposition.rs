#[test]
fn missing_settlement_origin_emits_no_fabricated_disposition() {
    let mut host = SelectedHost::new(Leg::Zero, T).unwrap();
    host.observe_settled(
        SettlementOrigin::unavailable(),
        Some(Stamp {
            order: NonZeroU64::MIN,
            tick: T + 12,
        }),
        SettledOutcome::Coalesced,
        None,
        &mut |_| panic!("missing source must not emit a disposition"),
    );
}
