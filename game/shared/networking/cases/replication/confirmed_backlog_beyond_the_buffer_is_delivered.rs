#[test]
fn confirmed_backlog_beyond_the_buffer_is_delivered() {
    // One stalled frame can queue more records than the buffer holds.
    let (stream, world) = receive(&[(2..=301, 301)]);
    assert!(!stream.failed);
    assert!(stream.pending.is_empty());
    assert_eq!(delivered(&world), (1..=301).collect::<Vec<_>>());
    assert_eq!(
        world.resource::<LastConfirmed>().0.unwrap().state,
        state(301)
    );

    // A full buffer that the next checkpoint covers must make room first.
    let (stream, world) = receive(&[(2..=257, 1), (258..=300, 300)]);
    assert!(!stream.failed);
    assert!(stream.pending.is_empty());
    assert_eq!(delivered(&world), (1..=300).collect::<Vec<_>>());

    // Only the records after the checkpoint count against the limit.
    let (stream, world) = receive(&[(2..=557, 301)]);
    assert!(!stream.failed);
    assert_eq!(stream.pending.len(), 256);
    assert_eq!(delivered(&world), (1..=301).collect::<Vec<_>>());
}
