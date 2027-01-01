#[test]
fn stopped_issuer_reports_refused_cleanup() {
    assert_eq!(
        finish_outcome(Some("ticket request refused"), false),
        Err("local issuer stopped: ticket request refused; private credential cleanup refused; diagnostics preserved".into())
    );
    assert_eq!(finish_outcome(None, true), Ok(()));
}
