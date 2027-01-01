// INERT direct include in supervisor.rs::tests. Uses timing_supervisor from
// request_cutoff_distinguishes_formation_dequeue_and_late_drain.rs.
// Sealed source A10386B1 / supervisor4810F4D3. No process or writer is created.
#[test]
fn selected_trace_retains_old_raw_reply_and_next_request() {
    let (mut supervisor, requests, completions) = timing_supervisor();
    let envelope = Envelope { session: HELD_ENVELOPE.incarnation, ..HELD_ENVELOPE };
    let (trace, events) = DeadlineTrace::channel(DeadlineSelection {
        run: 1, session: 2, host_pid: 3, host_birth: 4,
        first_tick: 1, last_tick: 3, limit: 64,
    }).unwrap();
    supervisor.select_deadline_trace(Arc::clone(&trace)).unwrap();
    assert_eq!(supervisor.identity().unwrap().pid, 456);
    let origin = Instant::now();
    let at = |micros: u64| origin + Duration::from_micros(micros);
    supervisor.try_exchange_with_clock(envelope, HELD_RECORD, at(2000),
        ExchangeMode::Normal, || at(1500)).unwrap();
    let request = requests.try_recv().unwrap();
    let early_reply = request.finish_validated_reply(envelope, HELD_RECORD, || at(1600));
    assert!(matches!(early_reply, Completion::Reply { .. }));
    assert!(matches!(supervisor.poll_reply_with_clock(|| at(2000)),
        Some(Completion::Expired { envelope: old, .. }) if old == envelope));
    supervisor.flush_deadline_points();
    completions.try_send(early_reply).unwrap();
    assert!(supervisor.poll_reply_with_clock(|| at(2100)).is_none());
    assert!(supervisor.pending.is_none());
    supervisor.flush_deadline_points();

    let next = Envelope { request: envelope.request + 1, tick: envelope.tick + 1, ..envelope };
    supervisor.try_exchange_with_clock(next, HELD_RECORD, at(4000),
        ExchangeMode::Normal, || at(2200)).unwrap();
    let request = requests.try_recv().unwrap();
    completions.try_send(request.finish_validated_reply(next, HELD_RECORD, || at(2300))).unwrap();
    assert!(matches!(supervisor.poll_reply_with_clock(|| at(2400)),
        Some(Completion::Reply { envelope: actual, record, .. })
            if actual == next && record == HELD_RECORD));
    supervisor.flush_deadline_points();
    let rows: Vec<_> = events.try_iter().collect();
    let old: Vec<_> = rows.iter().filter(|row| row.stage == "host-old-raw-dequeue").collect();
    assert_eq!(old.len(), 1);
    assert_eq!(old[0].envelope, envelope);
    assert_eq!(old[0].worker_pid, Some(456));
    assert_eq!(old[0].disposition, "reply");
    assert_eq!(old[0].observed, Some(envelope));
    let fresh: Vec<_> = rows.iter().filter(|row|
        row.stage == "host-raw-dequeue-observed" && row.envelope == next).collect();
    assert_eq!(fresh.len(), 1);
    assert_eq!(fresh[0].disposition, "reply");
    assert_eq!(fresh[0].observed, Some(next));
    assert_eq!(fresh[0].offset_ns, -1_600_000);
    assert_eq!(trace.binding(), (envelope.incarnation, 456, 0));
    assert_eq!(trace.counts(), (7, 0, 0));
}
