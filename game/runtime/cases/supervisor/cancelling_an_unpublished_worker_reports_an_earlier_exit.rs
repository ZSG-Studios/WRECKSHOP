#[test]
fn cancelling_an_unpublished_worker_reports_an_earlier_exit() {
    use std::io::Write;

    exit_when_told();
    let test = "cancelling_an_unpublished_worker_reports_an_earlier_exit";
    let (child, _stdin, _stdout) = held_child(test);
    let (mut live, _pipes) = loaded_worker(child);
    assert!(live.cancel().is_ok());
    assert!(live.child.try_wait().unwrap().is_some());

    let (mut child, mut stdin, _stdout) = held_child(test);
    stdin.write_all(&[7]).unwrap();
    assert_eq!(child.wait().unwrap().code(), Some(7));
    let (mut dead, _pipes) = loaded_worker(child);
    assert!(matches!(dead.cancel(), Err(Failure::Exited(Some(7)))));
}
