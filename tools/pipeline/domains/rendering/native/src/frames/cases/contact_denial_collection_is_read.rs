#[test]
fn contact_denial_collection_is_read() -> Result<()> {
    let run = closed_run("contact", "ContactDenial", "windows-live-contact-denial")?;
    let snapshot = load(&run.0, "A")?;
    assert_eq!(snapshot.report["role"], "A");
    assert_eq!(snapshot.report["process"], 12);
    Ok(())
}
