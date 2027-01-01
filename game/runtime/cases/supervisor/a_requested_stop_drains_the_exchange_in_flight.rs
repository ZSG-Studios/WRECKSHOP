#[test]
fn a_requested_stop_drains_the_exchange_in_flight() {
    exit_when_told();

    // The stop always arrives before the worker answers.
    for answers in [true, false] {
        let (child, _stdin, _stdout) =
            held_child("a_requested_stop_drains_the_exchange_in_flight");
        let (mut worker, pipes) = loaded_worker(child);
        let mut config = held_config();
        if !answers {
            config.silence_timeout = Duration::from_millis(100);
        }
        let signals = Arc::new(Signals::default());
        let stop = Arc::clone(&signals);
        let peer = thread::spawn(move || {
            let sent = pipes.sent.recv().unwrap();
            stop.stopped.store(true, Ordering::Release);
            thread::sleep(POLL_INTERVAL * 4);
            pipes.written.send(Ok(())).unwrap();
            let Frame::Exchange { envelope, record } = sent else {
                panic!("expected the exchange, got {sent:?}");
            };
            if answers {
                let reply = Frame::Reply { envelope, record };
                pipes.inbound.send(Ok(reply)).unwrap();
            }
            // An early hang-up would end the overrun as a closed pipe.
            pipes
        });
        let (requests, work) = mpsc::sync_channel(1);
        let (completed, completions) = mpsc::sync_channel(1);
        requests.send(held_request()).unwrap();

        let result = worker.serve(&config, &signals, &work, &completed);

        let completion = completions.try_recv().unwrap();
        let _pipes = peer.join().unwrap();
        if answers {
            assert!(result.is_ok(), "{result:?}");
            assert!(matches!(
                completion,
                Completion::Reply { envelope, record, .. }
                    if envelope == HELD_ENVELOPE && record == HELD_RECORD
            ));
        } else {
            assert!(matches!(result, Err(Failure::Silent)), "{result:?}");
            assert!(matches!(
                completion,
                Completion::Failed {
                    reason: Failure::Silent,
                    ..
                }
            ));
        }
    }
}
