#[test]
fn protocol_diagnostic_requires_authenticated_pre_join_mismatch() {
    assert!(observed_mismatch(true, true, 1, 2, [1; 32], [2; 32]));
    assert!(observed_mismatch(true, true, 1, 1, [1; 32], [2; 32]));
    assert!(!observed_mismatch(false, true, 1, 2, [1; 32], [2; 32]));
    assert!(!observed_mismatch(true, false, 1, 2, [1; 32], [2; 32]));
    assert!(!observed_mismatch(true, true, 1, 1, [1; 32], [1; 32]));
    assert!(!observed_mismatch(true, true, 1, 0, [1; 32], [2; 32]));
    assert!(!observed_mismatch(true, true, 1, 2, [1; 32], [0; 32]));
}
