#[test]
fn protocol_diagnostic_covers_each_hosts_installed_schema() {
    // A trial Host installs schema 3, or 4 with the incompatible test client.
    for installed in [3, 4] {
        assert!(observed_mismatch(true, true, installed, 1, [1; 32], [2; 32]));
        assert!(observed_mismatch(true, true, installed, installed, [1; 32], [2; 32]));
        assert!(!observed_mismatch(true, true, installed, installed, [1; 32], [1; 32]));
        assert!(!observed_mismatch(false, true, installed, 1, [1; 32], [2; 32]));
        assert!(!observed_mismatch(true, false, installed, 1, [1; 32], [2; 32]));
    }
    // A Host with no installed schema has nothing to compare against.
    assert!(!observed_mismatch(true, true, 0, 1, [1; 32], [2; 32]));
}
