#[test]
fn an_unwritten_trial_ledger_fails_the_run() {
    struct Closed;
    impl std::io::Write for Closed {
        fn write(&mut self, _: &[u8]) -> std::io::Result<usize> {
            Err(std::io::ErrorKind::BrokenPipe.into())
        }
        fn flush(&mut self) -> std::io::Result<()> {
            Ok(())
        }
    }
    let mut source = TrialFormation::new(1, false);
    let receipt = source.arm_receipt();
    drop(source);

    let error = trial_receipt_result(receipt.write(Closed, true, None)).unwrap_err();

    assert!(error.starts_with("client trial source write failed: "), "{error}");
}
