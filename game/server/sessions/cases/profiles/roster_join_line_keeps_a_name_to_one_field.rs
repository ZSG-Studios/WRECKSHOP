#[test]
fn roster_join_line_keeps_a_name_to_one_field() {
    fn line(name: Option<&str>) -> Option<String> {
        roster_line(
            2,
            &RosterPlayer {
                peer: Entity::PLACEHOLDER,
                epoch: 5,
                requested_display_name: name.map(|name| RequestedDisplayName(name.into())),
            },
        )
    }

    // A player without a requested name is not logged.
    assert_eq!(line(None), None);
    assert_eq!(
        line(Some("Alex")).as_deref(),
        Some("roster_join player=2 epoch=5 name_bytes=4 requested_name=Alex")
    );
    assert_eq!(
        line(Some("A\nhost stop x")).as_deref(),
        Some("roster_join player=2 epoch=5 name_bytes=13 requested_name=A%0Ahost%20stop%20x")
    );
    assert_eq!(
        line(Some("A epoch=9")).as_deref(),
        Some("roster_join player=2 epoch=5 name_bytes=9 requested_name=A%20epoch%3D9")
    );
    assert_eq!(
        line(Some("worker_lifetime_unavailable")).as_deref(),
        Some(
            "roster_join player=2 epoch=5 name_bytes=27 \
             requested_name=worker%5Flifetime%5Funavailable"
        )
    );
    let long = "a".repeat(256);
    assert_eq!(
        line(Some(&long)),
        Some(format!(
            "roster_join player=2 epoch=5 name_bytes=256 requested_name={}",
            "a".repeat(LOGGED_NAME_BYTES)
        ))
    );
}
