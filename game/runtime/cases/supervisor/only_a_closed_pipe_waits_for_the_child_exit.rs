#[test]
fn only_a_closed_pipe_waits_for_the_child_exit() {
    #[cfg(unix)]
    use std::os::unix::process::ExitStatusExt;
    #[cfg(windows)]
    use std::os::windows::process::ExitStatusExt;

    let exit = ExitStatus::from_raw(if cfg!(windows) { 7 } else { 7 << 8 });
    let later = Instant::now() + Duration::from_secs(30);
    for kind in [io::ErrorKind::UnexpectedEof, io::ErrorKind::BrokenPipe] {
        let closed = Failure::Transport(kind);
        let mut polls = 0;
        let confirmed = confirmed_exit(
            closed,
            || {
                polls += 1;
                Ok((polls == 3).then_some(exit))
            },
            later,
        );
        assert!(matches!(confirmed, Failure::Exited(Some(7))));
        assert_eq!(polls, 3);

        // A child that stays alive, or cannot be queried, keeps the reason.
        let alive = confirmed_exit(closed, || Ok(None), Instant::now());
        assert!(matches!(alive, Failure::Transport(actual) if actual == kind));
        let unknown = confirmed_exit(closed, || Err(io::ErrorKind::Other.into()), later);
        assert!(matches!(unknown, Failure::Transport(actual) if actual == kind));
    }
    for other in [
        Failure::Silent,
        Failure::StartupTimeout,
        Failure::Transport(io::ErrorKind::InvalidData),
        Failure::Transport(io::ErrorKind::Interrupted),
    ] {
        let kept = confirmed_exit(other, || panic!("{other:?} queried the child"), later);
        assert_eq!(format!("{kept:?}"), format!("{other:?}"));
    }
}
