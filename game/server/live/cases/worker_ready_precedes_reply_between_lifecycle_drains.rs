#[test]
fn worker_ready_precedes_reply_between_lifecycle_drains() {
    let mut journal = WorkerJournal::default();
    assert!(journal.next_lifecycle(|| None, |_| panic!("no observation")).is_none());

    let old_loss = Telemetry::Lost {
        incarnation: 1,
        pid: Some(31),
        reason: worker::Failure::Exited(Some(1)),
    };
    let ready = Telemetry::Ready {
        incarnation: 2,
        pid: 32,
        load_instance: 9,
        loaded_digest: [7; 32],
        cold: Duration::from_millis(1),
        recovery: Some(Duration::from_millis(2)),
    };
    let mut pending = [old_loss, ready].into_iter();
    let mut rows = Vec::new();
    let exchange = || Observation::Worker {
        tick: 4,
        request_tick: 4,
        exchange_elapsed: Duration::from_millis(1),
        worker_pid: Some(32),
        request_id: 5,
        incarnation: 2,
        returned_request_id: Some(5),
        returned_incarnation: Some(2),
        outcome: "reply",
        failure: None,
    };

    journal.record_exchange(exchange(), || pending.next(), |row| rows.push(row));
    assert!(matches!(rows.as_slice(), [
        Observation::WorkerLost { incarnation: 1, .. },
        Observation::WorkerReady { incarnation: 2, pid: 32, load_instance: 9, loaded_digest, .. },
        Observation::Worker { outcome: "reply", returned_incarnation: Some(2), .. },
    ] if *loaded_digest == [7; 32]));

    journal.record_exchange(exchange(), || panic!("already journaled"), |row| rows.push(row));
    assert_eq!(rows.len(), 4);

    let mut missing = WorkerJournal::default();
    let mut incomplete = Vec::new();
    missing.record_exchange(exchange(), || None, |row| incomplete.push(row));
    assert!(matches!(
        incomplete.as_slice(),
        [Observation::Worker { outcome: "reply", .. }]
    ));

    let mut take = || journal.next_lifecycle(
        || panic!("deferred first"),
        |_| panic!("no duplicate lifecycle row"),
    );
    assert!(matches!(take(), Some(Telemetry::Lost { incarnation: 1, .. })));
    assert!(matches!(take(), Some(Telemetry::Ready { incarnation: 2, .. })));
    assert!(journal.next_lifecycle(|| None, |_| panic!("no observation")).is_none());
}
