#[test]
fn deadline_channel_retains_selection_without_writer() {
    let selected=DeadlineSelection {host_pid:42,host_birth:54,..intent()};
    let (trace,receiver)=DeadlineTrace::channel(selected).expect("bounded real channel");
    let retained=trace.selection();
    assert_eq!((retained.run,retained.session),(101,202));
    assert_eq!((retained.host_pid,retained.host_birth),(42,54));
    assert_eq!((retained.first_tick,retained.last_tick,retained.limit),(2762,2764,32));
    assert_eq!(trace.counts(),(0,0,0));
    assert_eq!(trace.binding(),(0,0,0));
    assert!(matches!(receiver.try_recv(),Err(std::sync::mpsc::TryRecvError::Empty)));
    // Channel construction does not start the separately owned sidecar writer.
}
