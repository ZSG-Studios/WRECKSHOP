#[test]
fn unknown_collection_mode_is_refused() -> Result<()> {
    let why = refusal("unknown", "ContactGranted", "windows-live-contact-denial")?;
    assert!(why.contains("Unsupported closed Movement collection"), "{why}");
    Ok(())
}
