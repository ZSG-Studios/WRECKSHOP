// L194 inert rebind; original seed SHA256 044FDB9F783B03FFCF32784507C61FF05A9F059B16FA838EE9AE9AB81EBC1ADF
// Actual sealed source pair A10386B13C6C68BDB4D2BF85CBAC15E9E6AD5B1E14D997367404C720CC81F964.
// INERT PRIVATE PROPOSAL: no include, registration, compile or execution.
// Rebound to SEALED L169 A10386B1; subsequent candidates require independent rebind.
// supervisor.rs SHA256 4810F4D3FE272CB970518E31D9C3BD02BB5075146F788685A5B734768E645546
// worker.rs SHA256 6D438199CEADD39AAEDC05DF675BAFC7F076419534CE3B90A86948661125E9D2
// fixture-aliases.proposed.json SHA256 2047D549DFF69397FF9DD60C37908C143168DB10CBAAFAF5E91C0C6566D9F0FA
// Existing authority no-late-commit proof is separate.
// NOT COVERED: installer/default sidecar output, disabled timing equivalence,
// signed/absent metadata, crossing between successive decision/elapsed samples,
// send/dequeue races, drop/partial footer or stalled-writer shutdown.
// No installer fixture, diagnostic hook or public selector is introduced.
// Adapted from L129 supervisor-timing.rs.txt SHA256 8E0919CC89ADA58F6C8421FA435FF15C7FB4E7CEF83CCF6E56841D7C8491AF8F
// Direct include inside supervisor.rs::tests; existing held_request PID456 retained.
fn timing_supervisor() -> (Supervisor, Receiver<Request>, SyncSender<Completion>) {
    let (requests, request_rx) = mpsc::sync_channel(1);
    let (completion_tx, completions) = mpsc::sync_channel(1);
    let signals = Arc::new(Signals::default());
    signals.pid.store(456, Ordering::Relaxed);
    signals.incarnation.store(HELD_ENVELOPE.incarnation, Ordering::Release);
    (Supervisor {
        requests,
        completions: Mutex::new(completions),
        telemetry: Mutex::new(mpsc::sync_channel(1).1),
        #[cfg(debug_assertions)]
        qualification: Mutex::new(mpsc::sync_channel(1).1),
        signals,
        pending: None,
        deadline_points: [None; 8],
        deadline_overflow: 0,
    }, request_rx, completion_tx)
}

#[test]
fn request_cutoff_distinguishes_formation_dequeue_and_late_drain() {
    let origin = Instant::now();
    let at = |micros| origin + Duration::from_micros(micros);
    let deadline = at(2000);
    for (ready, dequeue, forms_reply, returns_reply, drain) in [
        (1600, 1700, true, true, false),
        (1999, 1999, true, true, false),
        (1600, 2000, true, false, false),
        (1600, 2001, true, false, false),
        (2000, 2001, false, false, false),
        (2001, 2100, false, false, false),
        (1600, 2100, true, false, true),
    ] {
        let (mut supervisor, requests, completions) = timing_supervisor();
        for rejected_at in [deadline, at(2001)] {
            assert_eq!(supervisor.try_exchange_with_clock(
                HELD_ENVELOPE, HELD_RECORD, deadline, ExchangeMode::Normal, || rejected_at,
            ), Err(SubmitError::Expired));
            assert!(matches!(requests.try_recv(), Err(mpsc::TryRecvError::Empty)));
            assert!(supervisor.pending.is_none());
        }
        let identity = supervisor.try_exchange_with_clock(
            HELD_ENVELOPE, HELD_RECORD, deadline, ExchangeMode::Normal, || at(1500),
        ).unwrap();
        assert_eq!(identity.pid, 456);
        let request = requests.try_recv().unwrap();
        assert_eq!(request.submitted, at(1500));
        assert_eq!(request.deadline, deadline);
        assert_eq!(request.deadline - request.submitted, Duration::from_micros(500));
        let formed = request.finish_validated_reply(HELD_ENVELOPE, HELD_RECORD, || at(ready));
        match formed {
            Completion::Reply { envelope, record, elapsed } if forms_reply => {
                assert_eq!(envelope, HELD_ENVELOPE);
                assert_eq!(record, HELD_RECORD);
                assert_eq!(elapsed, at(ready) - request.submitted);
            }
            Completion::Expired { envelope, .. } if !forms_reply => {
                assert_eq!(envelope, HELD_ENVELOPE);
            }
            other => panic!("unexpected producer result at {ready}: {other:?}"),
        }
        if drain {
            assert!(supervisor.poll_reply_with_clock(|| at(1999)).is_none());
            assert!(matches!(
                supervisor.poll_reply_with_clock(|| deadline),
                Some(Completion::Expired { envelope, .. }) if envelope == HELD_ENVELOPE
            ));
            assert!(supervisor.pending.as_ref().unwrap().reported_expiry);
            assert!(supervisor.poll_reply_with_clock(|| at(2001)).is_none());
        }

        completions.try_send(formed).unwrap();
        match supervisor.poll_reply_with_clock(|| at(dequeue)) {
            Some(Completion::Reply { envelope, record, .. }) if returns_reply => {
                assert_eq!(envelope, HELD_ENVELOPE);
                assert_eq!(record, HELD_RECORD);
            }
            Some(Completion::Expired { envelope, .. }) if !returns_reply && !drain => {
                assert_eq!(envelope, HELD_ENVELOPE);
            }
            None if drain => {}
            other => panic!("unexpected dequeue result at {dequeue}: {other:?}"),
        }
        assert!(supervisor.pending.is_none());

        if drain {
            let next = Envelope { request: HELD_ENVELOPE.request + 1,
                tick: HELD_ENVELOPE.tick + 1, ..HELD_ENVELOPE };
            supervisor.try_exchange_with_clock(
                next, HELD_RECORD, at(4000), ExchangeMode::Normal, || at(2200),
            ).unwrap();
            let request = requests.try_recv().unwrap();
            completions.try_send(
                request.finish_validated_reply(next, HELD_RECORD, || at(2300)),
            ).unwrap();
            assert!(matches!(
                supervisor.poll_reply_with_clock(|| at(2400)),
                Some(Completion::Reply { envelope, record, .. })
                    if envelope == next && record == HELD_RECORD
            ));
        }
    }
}
