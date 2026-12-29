#[test]
fn same_update_checks_current_real_stamp() {
    let mut real = Time::<Real>::default();
    assert!(!same_real_pair(&real, &real));
    let start = real.startup();
    real.update_with_instant(start);
    let recorded = real;
    assert!(same_real_pair(&real, &recorded));
    real.update_with_instant(start + std::time::Duration::from_millis(1));
    assert!(!same_real_pair(&real, &recorded));
}
