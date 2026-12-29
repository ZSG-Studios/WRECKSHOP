#[test]
fn expiry_keeps_original_boundary() {
    // Original production strict-expiry coverage remains in restoration::tests;
    // this checks that telemetry does not replace the activation predicate.
    assert!(!restoration::ready_for_activation(false, true, 19, 19));
    assert!(!restoration::ready_for_activation(true, false, 19, 19));
    assert!(!restoration::ready_for_activation(true, true, 18, 19));
    assert!(restoration::ready_for_activation(true, true, 19, 19));
}
