#[test]
fn server_file_ready_and_extra_output_keep_distinct_bounded_frames() {
    let broken = Arc::new(AtomicBool::new(false));
    let (send, receive) = mpsc::sync_channel(1);
    let ready = b"{\"Version\":1,\"Id\":0,\"Status\":\"ready\",\"Bytes\":[]}\n";
    read_frames(&ready[..], send, broken.clone());
    assert!(!broken.load(Ordering::Acquire));
    assert!(
        response(&receive.try_recv().unwrap().unwrap(), 0, true)
            .unwrap()
            .is_empty()
    );
    assert!(matches!(
        receive.try_recv(),
        Err(TryRecvError::Disconnected)
    ));

    let broken = Arc::new(AtomicBool::new(false));
    let (send, receive) = mpsc::sync_channel(1);
    let mut extra = ready.to_vec();
    extra.extend_from_slice(ready);
    read_frames(&extra[..], send, broken.clone());
    assert!(broken.load(Ordering::Acquire));
    assert_eq!(
        receive.try_recv().unwrap().unwrap(),
        &ready[..ready.len() - 1]
    );
    assert!(matches!(
        receive.try_recv(),
        Err(TryRecvError::Disconnected)
    ));
}
