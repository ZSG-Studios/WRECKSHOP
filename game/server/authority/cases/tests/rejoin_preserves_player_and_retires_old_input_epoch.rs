#[test]
fn rejoin_preserves_player_and_retires_old_input_epoch() {
    let (mut a, p) = fixture(7);
    let old = a.identity(p).unwrap();
    a.disconnect(p);
    let new = a.admit(p, 11, &auth(7, 11)).unwrap();
    assert_eq!(new.player, old.player);
    assert_ne!(new.generation, old.generation);
    assert_eq!(
        a.enqueue(
            p,
            InputIntent {
                epoch: old.generation,
                sequence: 1,
                target_tick: 2,
                action: Action::Take
            },
            true
        ),
        Err(Refusal::Stale)
    );
}
