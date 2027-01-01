#[test]
fn idle_pipe_eof_reports_only_a_confirmed_child_exit() {
    #[cfg(unix)]
    use std::os::unix::process::ExitStatusExt;
    #[cfg(windows)]
    use std::os::windows::process::ExitStatusExt;

    let eof = || Ok(Err(live::read_frame(&mut io::empty()).unwrap_err()));
    let exit = ExitStatus::from_raw(if cfg!(windows) { 7 } else { 7 << 8 });
    assert!(matches!(
        check_idle_worker(eof(), || Ok(Some(exit))),
        Err(Failure::Exited(Some(7)))
    ));
    assert!(matches!(
        check_idle_worker(eof(), || Ok(None)),
        Err(Failure::Transport(io::ErrorKind::UnexpectedEof))
    ));
    assert!(matches!(
        check_idle_worker(eof(), || Err(io::ErrorKind::Other.into())),
        Err(Failure::Transport(io::ErrorKind::UnexpectedEof))
    ));
    assert!(matches!(
        check_idle_worker(Err(mpsc::TryRecvError::Disconnected), || Ok(None)),
        Err(Failure::Transport(io::ErrorKind::BrokenPipe))
    ));
    assert!(check_idle_worker(Err(mpsc::TryRecvError::Empty), || Ok(None)).is_ok());
    assert!(matches!(
        check_idle_worker(Ok(Ok(Frame::Shutdown)), || panic!("unsolicited frame queried exit")),
        Err(Failure::Transport(io::ErrorKind::InvalidData))
    ));
}
