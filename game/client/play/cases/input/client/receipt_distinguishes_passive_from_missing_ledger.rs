#[test]
fn receipt_distinguishes_passive_from_missing_ledger() {
    let text = passive_receipt_text();
    assert_eq!(text.lines().count(), 1);
    assert!(text.contains("mode=passive ledger=observed app_exit_ok=true pf1_closed=Some(true) formations=0 occurrences=0"));
    assert!(text.trim_end().ends_with("locally_accounted=true"));

    let mut trial = TrialFormation::new(100, true);
    let receipt = trial.arm_receipt();
    let mut output = Vec::new();
    receipt.write(&mut output, false, None).unwrap();
    assert_eq!(String::from_utf8(output).unwrap(), "client_trial_source_end segment_tick=100 mode=authored ledger=unavailable app_exit_ok=false pf1_closed=None
");
}
