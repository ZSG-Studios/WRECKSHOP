#[test]
fn ordinary_registration_stays_separate() {
    use lightyear::prelude::AppMessageExt;
    let mut app = role_app();
    protocol::register(&mut app);
    assert!(app.is_message_registered::<InputIntent>());
    assert!(!app.is_message_registered::<GameplayInput>());
}
