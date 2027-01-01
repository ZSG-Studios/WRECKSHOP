#[test]
fn contact_denial_and_other_scopes_do_not_mix() -> Result<()> {
    for (name, mode, scope) in [
        ("contact-full", "ContactDenial", "windows-live-full"),
        ("full-contact", "Full", "windows-live-contact-denial"),
        ("early-contact", "EarlyMovement", "windows-live-contact-denial"),
    ] {
        let why = refusal(name, mode, scope)?;
        assert!(why.contains("Collection, plan or client identity differs"), "{name}: {why}");
    }
    Ok(())
}
