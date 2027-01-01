#[test]
fn unconfirmed_backlog_beyond_the_buffer_fails_the_stream() {
    let (stream, world) = receive(&[(2..=257, 1)]);
    assert!(!stream.failed);
    assert_eq!(stream.pending.len(), 256);
    assert_eq!(delivered(&world), [1]);

    let (stream, world) = receive(&[(2..=258, 1)]);
    assert!(stream.failed);
    assert!(stream.pending.is_empty());
    assert!(world.resource::<LastConfirmed>().0.is_none());
    assert_eq!(delivered(&world), [1]);
}
