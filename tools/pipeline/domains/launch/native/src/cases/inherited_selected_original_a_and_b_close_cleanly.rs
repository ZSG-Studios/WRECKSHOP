#[test]
fn inherited_selected_original_a_and_b_close_cleanly(){
    for role in [crate::steady_initial_protocol::Role::A,crate::steady_initial_protocol::Role::B]{
        exercise(Some(Nomination{run:31,role}),Some("bootstrap=selected"));
    }
}
