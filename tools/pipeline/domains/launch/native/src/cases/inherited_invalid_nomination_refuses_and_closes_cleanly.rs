#[test]
fn inherited_invalid_nomination_refuses_and_closes_cleanly(){
    exercise(Some(Nomination{run:0,role:crate::steady_initial_protocol::Role::A}),None);
}