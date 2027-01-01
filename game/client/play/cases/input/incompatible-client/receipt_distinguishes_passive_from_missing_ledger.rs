#[test]
fn receipt_distinguishes_passive_from_missing_ledger() {
    assert_passive_and_missing_receipt_results();
}
