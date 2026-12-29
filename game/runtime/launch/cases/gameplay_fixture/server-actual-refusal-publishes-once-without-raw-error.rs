#[test]
fn actual_refusal_publishes_once_without_raw_error() {
    use crate::runtime::launch::gameplay::HostStartup;

    let (scope, native, record) = fixture();
    let host = HostCallbacks::new(scope);
    host.supply(record, native).unwrap();
    host.publisher()(Err("synthetic refusal"));
    assert_eq!(host.observed().unwrap().value, ResultValue::HostRefused);
    host.publisher()(Err("second synthetic refusal"));
    assert_eq!(host.observed().unwrap().value, ResultValue::HostRefused);

    // A second refusal would be indistinguishable from an overwrite.
    let mut startup = HostStartup::unarmed(record.proposal.mode);
    let bound = startup
        .bind(
            record.proposal,
            native.source,
            record.minimum_lead,
            native.source.tick.get(),
            |_| Ok(()),
        )
        .unwrap();
    host.publisher()(Ok(bound));
    assert_eq!(host.observed().unwrap().value, ResultValue::HostRefused);
}
