#[test]
fn hold_refuses_inputs_it_cannot_own() {
    let folder = Folder::new("refuse");
    let input = folder.0.join("input");
    fs::write(&input, "original").unwrap();
    let mut held = Held::default();

    let writer = OpenOptions::new().write(true).open(&input).unwrap();
    assert!(held.add("file", &input).is_err());
    drop(writer);
    assert!(held.add("file", &folder.0.join("missing")).is_err());
    assert!(held.add("file", &folder.0).is_err());
    assert!(held.add("tree", &input).is_err());
    assert!(held.add("absent", &input).is_err());
    assert!(held.add("file", &PathBuf::from("relative")).is_err());
    assert_eq!(held.count(), 0);

    // The same refusal through the pipe ends the holder.
    let (send, lines) = mpsc::channel::<io::Result<String>>();
    send.send(Ok(format!("file {}", folder.0.join("missing").display()))).unwrap();
    send.send(Ok("check 1".to_owned())).unwrap();
    let mut output = Vec::new();
    assert!(!serve(lines, &mut output, || true, Duration::from_secs(5)).unwrap());
    assert_eq!(output, b"refused 1\n");
}
