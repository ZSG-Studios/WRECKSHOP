#[test]
fn receipt_preserves_original_retry_and_unknown_results() {
    let text = authored_receipt_text();
    let lines: Vec<_> = text.lines().collect();
    assert_eq!(lines.len(), 4);
    check_occurrences(&lines);
    assert!(
        lines[3]
            .contains("pending=1 not_appended=1 missing_formations=3 unsubmitted_originals=0")
    );
    assert!(lines[3].ends_with("locally_accounted=false"));
}
