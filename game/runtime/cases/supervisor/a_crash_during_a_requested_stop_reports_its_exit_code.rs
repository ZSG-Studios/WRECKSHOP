#[test]
fn a_crash_during_a_requested_stop_reports_its_exit_code() {
    use std::io::{Read, Write};

    exit_when_told();
    let (child, mut stdin, mut stdout) =
        held_child("a_crash_during_a_requested_stop_reports_its_exit_code");
    let (mut worker, pipes) = loaded_worker(child);
    let signals = Arc::new(Signals::default());
    let stop = Arc::clone(&signals);
    let peer = thread::spawn(move || {
        pipes.sent.recv().unwrap();
        pipes.written.send(Ok(())).unwrap();
        stop.stopped.store(true, Ordering::Release);
        stdin.write_all(&[7]).unwrap();
        // The real reader also sees this pipe close just before the exit.
        stdout.read_to_end(&mut Vec::new()).unwrap();
        let eof = live::read_frame(&mut io::empty()).unwrap_err();
        pipes.inbound.send(Err(eof)).unwrap();
        pipes
    });
    let (requests, work) = mpsc::sync_channel(1);
    let (completed, completions) = mpsc::sync_channel(1);
    requests.send(held_request()).unwrap();

    let result = worker.serve(&held_config(), &signals, &work, &completed);

    let _pipes = peer.join().unwrap();
    assert!(matches!(result, Err(Failure::Exited(Some(7)))), "{result:?}");
    assert!(matches!(
        completions.try_recv().unwrap(),
        Completion::Failed {
            reason: Failure::Exited(Some(7)),
            ..
        }
    ));
}
