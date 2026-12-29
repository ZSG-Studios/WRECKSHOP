#[test]
fn movement_session_stream_boundaries() {
    let (to_worker, to_host) = movement_pipes();
    for cut in 0..=to_worker.len() {
        check_stream_split(&to_worker, &host_frames(), cut);
    }
    for cut in 0..=to_host.len() {
        check_stream_split(&to_host, &worker_frames(), cut);
    }
}
