#[test]
fn only_actual_host_bind_supplies_the_accepted_proposal() {
    use crate::runtime::launch::gameplay::HostStartup;
    let (scope, native, record) = fixture();
    let core = HostCallbacks::new(scope);
    core.supply(record, native).unwrap();
    let selection = core.next_selection()().unwrap().unwrap();
    let mut host = HostStartup::unarmed(Mode::Zero);
    let actual = host
        .bind(
            selection.proposal,
            selection.retained_source,
            selection.minimum_anchor_lead,
            10,
            |_| Ok(()),
        )
        .unwrap();
    core.publisher()(Ok(actual));
    assert_eq!(
        core.observed().unwrap().value,
        ResultValue::Accepted(actual.proposal())
    );
    assert!(
        host.bind(
            selection.proposal,
            selection.retained_source,
            selection.minimum_anchor_lead,
            10,
            |_| Ok(())
        )
        .is_err()
    );
}
