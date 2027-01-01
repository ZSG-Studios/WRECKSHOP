// gameplay-contact-presenter feeds these same files to the Lua consumer.
#[test]
fn the_presenter_lines_match_the_checked_in_originals() {
    assert_eq!(
        original_a().contact_denial_line().as_deref(),
        Some(include_str!("presenter_a.txt"))
    );
    assert_eq!(
        original_b().contact_denial_line().as_deref(),
        Some(include_str!("presenter_b.txt"))
    );
}
