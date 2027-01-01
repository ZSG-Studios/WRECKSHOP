#[test]
fn rejects_unrelated_frame_directory_from_staged_cwd() {
    let cwd = Path::new("workspace/.data/testing/experiences/movement/multiplayer/run/stage/movement");
    let root = Path::new("workspace/.data/validation/launch/01234567-89AB-CDEF-0123-456789ABCDEF");
    let accepts = |cwd: &Path, root: &Path, trace: &str, run, session, process| {
        launcher_frame_destination(cwd, root, OsStr::new(trace), run, session, process).is_some()
    };
    assert!(!accepts(cwd, root, "B.trace.jsonl", 70, 70, 72));
    assert!(!accepts(cwd, root, "A.trace.jsonl", 71, 70, 72));
    assert!(!accepts(cwd, root, "A.trace.jsonl", 70, 70, 71));
    for place in [
        Path::new("workspace/.data/testing/experiences/movement/multiplayer/run/stage/other"),
        Path::new("workspace/.data/testing/other/run/stage/movement"),
    ] {
        assert!(!accepts(place, root, "A.trace.jsonl", 70, 70, 72));
    }
    let foreign_workspace = Path::new(
        "elsewhere/.data/validation/launch/01234567-89AB-CDEF-0123-456789ABCDEF",
    );
    assert!(!accepts(cwd, foreign_workspace, "A.trace.jsonl", 70, 70, 72));
    let foreign_run_layout = Path::new("workspace/.data/validation/launch/arbitrary");
    assert!(!accepts(cwd, foreign_run_layout, "A.trace.jsonl", 70, 70, 72));
    assert!(!accepts(cwd, &root.join("frames/B"), "A.trace.jsonl", 70, 70, 72));
}
