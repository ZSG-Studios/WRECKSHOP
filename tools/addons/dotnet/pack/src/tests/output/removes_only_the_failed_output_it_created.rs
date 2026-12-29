#[test]
fn removes_only_the_failed_output_it_created() {
    let folder =
        std::env::temp_dir().join(format!("wreckshop-pack-output-{}", std::process::id()));
    fs::create_dir(&folder).unwrap();
    let partial = |file: &mut File| {
        file.write_all(b"half")?;
        Err(io::Error::other("disk full"))
    };

    let new = folder.join("new");
    let error = create_with(&new, partial).unwrap_err();
    assert!(error.contains("disk full"), "{error}");
    assert!(!new.exists());

    let old = folder.join("old");
    fs::write(&old, b"kept").unwrap();
    create(&old, b"other").unwrap_err();
    assert_eq!(fs::read(&old).unwrap(), b"kept");
    fs::remove_dir_all(&folder).unwrap();
}
