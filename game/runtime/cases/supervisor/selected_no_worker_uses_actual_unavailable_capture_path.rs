// INERT direct include in supervisor.rs::tests; depends on timing_supervisor.
// Calls actual answer_without_worker with finite in-memory connected input.
// Verifies actual observations, not concurrent dequeue/send-return ordering.
#[test]
fn selected_no_worker_uses_actual_unavailable_capture_path() {
    let (supervisor, _, _) = timing_supervisor();
    let (trace, events) = DeadlineTrace::channel(DeadlineSelection {
        run: 1, session: 2, host_pid: 3, host_birth: 4,
        first_tick: 1, last_tick: 3, limit: 64,
    }).unwrap();
    supervisor.select_deadline_trace(Arc::clone(&trace)).unwrap();
    supervisor.identity().unwrap();
    let request = Request { envelope: Envelope {
        session: HELD_ENVELOPE.incarnation, ..HELD_ENVELOPE
    }, ..held_request() };
    let (input, requests) = mpsc::sync_channel(1);
    let (completions, output) = mpsc::sync_channel(1);
    input.try_send(request).unwrap();
    drop(input); // The real receive loop processes one request, then disconnects.
    assert!(!answer_without_worker(&supervisor.signals, &requests, &completions, None));
    let elapsed = match output.try_recv().unwrap() {
        Completion::Unavailable { envelope, elapsed } => {
            assert_eq!(envelope, request.envelope);
            elapsed
        }
        other => panic!("unexpected no-worker completion: {other:?}"),
    };
    let rows: Vec<_> = events.try_iter().collect();
    assert_eq!(rows.len(), 3);
    assert_eq!(rows[0].stage, "no-worker-completion-observed");
    assert_eq!(rows[1].stage, "completion-send-attempt");
    assert_eq!(rows[2].stage, "completion-send-return");
    assert_eq!(rows[2].disposition, "sent");
    for row in &rows {
        assert_eq!(row.envelope, request.envelope);
        assert_eq!(row.worker_pid, Some(456));
    }
    assert!(rows[0].offset_ns <= rows[1].offset_ns);
    assert!(rows[1].offset_ns <= rows[2].offset_ns);
    let first_elapsed = rows[0].offset_ns
        + request.deadline.duration_since(request.submitted).as_nanos() as i128;
    assert!(first_elapsed >= elapsed.as_nanos() as i128);
    assert_eq!(trace.counts(), (3, 0, 0));
}
