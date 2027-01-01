#[test]
fn take_after_a_later_move_still_takes() {
    let (mut a, peer) = fixture(7);
    a.owner = None;
    send(&mut a, peer, 2, 2, Action::Move(1)).unwrap();
    assert_eq!(next_tick(&mut a)[0].refusal, Some(Refusal::NotOwner));
    send(&mut a, peer, 1, 2, Action::Take).unwrap();
    assert_eq!(next_tick(&mut a)[0].refusal, None);
    assert_eq!(a.owner(), Some(7));
}
