#[test]
fn lifetime_short_write_never_finishes_the_record() {
    use std::io::Write;

    #[derive(Default)]
    struct Sink {
        writes: Vec<Vec<u8>>,
        flushes: usize,
        short: bool,
    }

    impl Write for Sink {
        fn write(&mut self, source: &[u8]) -> io::Result<usize> {
            let count = if self.short { source.len() - 1 } else { source.len() };
            self.writes.push(source[..count].to_vec());
            Ok(count)
        }

        fn flush(&mut self) -> io::Result<()> {
            self.flushes += 1;
            Ok(())
        }
    }

    let row = serde_json::json!({"event": "started"});
    let mut complete = Sink::default();
    lifetime::Observation::write_record(&mut complete, &row).unwrap();
    assert_eq!(complete.writes, [b"{\"event\":\"started\"}\n".to_vec()]);
    assert_eq!(complete.flushes, 1);

    let mut short = Sink {
        short: true,
        ..Sink::default()
    };
    let failure = lifetime::Observation::write_record(&mut short, &row).unwrap_err();
    assert_eq!(failure.kind(), io::ErrorKind::WriteZero);
    assert_eq!(short.writes, [b"{\"event\":\"started\"}".to_vec()]);
    assert_eq!(short.flushes, 0);
}
