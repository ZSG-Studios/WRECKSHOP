#[test]
fn both_roles_register_the_selected_type() {
    use lightyear::prelude::AppMessageExt;
    let mut app = role_app();
    register_selected_messages(&mut app);
    assert!(app.is_message_registered::<GameplayInput>());
    assert!(!app.is_message_registered::<InputIntent>());
}
