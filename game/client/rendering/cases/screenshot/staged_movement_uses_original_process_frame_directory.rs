#[test]
fn staged_movement_uses_original_process_frame_directory() {
    let cwd = Path::new("workspace/.data/testing/experiences/movement/multiplayer/run/stage/movement");
    let root = Path::new("workspace/.data/validation/launch/01234567-89AB-CDEF-0123-456789ABCDEF");
    assert_eq!(
        launcher_frame_destination(cwd, root, OsStr::new("A.trace.jsonl"), 70, 70, 72),
        Some(root.join("frames/A")),
    );
    assert_eq!(
        launcher_frame_destination(cwd, root, OsStr::new("BClean.trace.jsonl"), 70, 70, 74),
        Some(root.join("frames/BClean")),
    );
    let blank_cwd = cwd.with_file_name("blank");
    assert_eq!(
        launcher_frame_destination(
            &blank_cwd, root, OsStr::new("Blank.trace.jsonl"), 70, 70, 76,
        ),
        Some(root.join("frames/Blank")),
    );
}
