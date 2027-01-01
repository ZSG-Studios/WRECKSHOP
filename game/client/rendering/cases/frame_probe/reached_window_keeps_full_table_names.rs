#[test]
fn reached_window_keeps_full_table_names() {
    let directory = std::env::temp_dir().join(format!("ws-probe-full-{}", std::process::id()));
    std::fs::create_dir(&directory).unwrap();
    let shared = Arc::new(Shared::new(directory.clone()));
    shared.start.set(204).unwrap();
    let (ready, full) = mpsc::sync_channel(2);
    for slot in 0..2 {
        let mut recorder = Recorder {
            shared: shared.clone(),
            slot,
            ready: ready.clone(),
            open: true,
        };
        recorder.finish_if_due(204 + WINDOW - 1);
        assert!(!recorder.open);
    }
    assert_eq!(full.try_iter().count(), 2);
    shared.seal();

    let phases = std::fs::read_to_string(directory.join("frame-phases.tsv")).unwrap();
    assert!(phases.starts_with("# frame-phase-v1\twindow=384\tanchor=204\n"));
    assert!(!directory.join("frame-phases.incomplete.tsv").exists());
    std::fs::remove_dir_all(&directory).unwrap();
}
