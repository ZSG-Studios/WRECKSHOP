#[test]
fn replayed_late_release_has_no_second_effect() {
    let (mut a, peer) = fixture(7);
    send(&mut a, peer, 2, 2, Action::Move(1)).unwrap();
    next_tick(&mut a);
    send(&mut a, peer, 1, 2, Action::Release).unwrap();
    next_tick(&mut a);
    a.owner = Some(7);
    // Still in the history: the unchanged duplicate is ignored.
    send(&mut a, peer, 1, 2, Action::Release).unwrap();
    assert!(next_tick(&mut a).is_empty());
    assert_eq!(a.owner(), Some(7));
    settle_moves(&mut a, peer, 3..=130);
    assert_eq!(
        send(&mut a, peer, 1, 2, Action::Release),
        Err(Refusal::Stale)
    );
    assert_eq!(a.owner(), Some(7));
}
