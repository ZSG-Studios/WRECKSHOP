#[test]
fn server_file_pipe_write_failure_closes_its_bounded_channel() {
    struct Broken;
    impl Write for Broken {
        fn write(&mut self, _: &[u8]) -> io::Result<usize> {
            Err(refused())
        }
        fn flush(&mut self) -> io::Result<()> {
            Ok(())
        }
    }
    let broken = Arc::new(AtomicBool::new(false));
    let (send, receive) = mpsc::sync_channel(1);
    let (done, result) = mpsc::sync_channel(1);
    send.try_send(WriteFrame {
        bytes: vec![1],
        done,
    })
    .unwrap();
    write_frames(Broken, receive, broken.clone());
    assert!(broken.load(Ordering::Acquire));
    assert!(result.try_recv().unwrap().is_err());
    let (done, _) = mpsc::sync_channel(1);
    assert!(
        send.try_send(WriteFrame {
            bytes: vec![1],
            done
        })
        .is_err()
    );
}
