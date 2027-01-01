#[test]
fn early_exit_keeps_partial_rows_marked_incomplete() {
    let directory = std::env::temp_dir().join(format!("ws-probe-partial-{}", std::process::id()));
    std::fs::create_dir(&directory).unwrap();
    // A file already in place fails that one table only.
    std::fs::write(directory.join("frame-prepare.incomplete.tsv"), "taken").unwrap();
    let shared = Arc::new(Shared::new(directory.clone()));
    shared.start.set(204).unwrap();
    let (ready, _full) = mpsc::sync_channel(2);
    let mut recorder = Recorder {
        shared: shared.clone(),
        slot: 0,
        ready,
        open: true,
    };
    recorder.push(Row {
        clock: None,
        bevy: 204,
        pf1: 301,
        marks: [Some(18), Some(23), None, None, None, None, None],
        preparation: [None; 3],
        fixed: None,
        fixed_visits: Some(0),
        confirmations: None,
    });
    drop(ExitGuard(shared));

    let read = |name: &str| std::fs::read_to_string(directory.join(name));
    let phases = read("frame-phases.incomplete.tsv").unwrap();
    assert!(phases.starts_with("# incomplete\twindow=384\tapp_rows=1\trender_rows=0\n"));
    assert!(phases.contains("\napp\t204\t301\t18\t23\t"));
    assert!(read("frame-runner.incomplete.tsv").is_ok());
    assert_eq!(read("frame-prepare.incomplete.tsv").unwrap(), "taken");
    assert!(read("frame-phases.tsv").is_err());
    std::fs::remove_dir_all(&directory).unwrap();
}
