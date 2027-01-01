#[test]
fn replacement_generation_overflow_preserves_current_admission() {
    let (mut authority, original) = fixture(7);
    // Bits 1 are `Entity::PLACEHOLDER`, which the fixture already admits.
    let replacement = Entity::from_bits(2);
    assert_ne!(replacement, original);
    let current = authority.identity(original).unwrap();
    let pending = authority.prepare(original, 1, 1, 1, 750, false).unwrap();
    let revision = authority.revision();
    authority.players.get_mut(&7).unwrap().generation = u32::MAX;
    let player = authority.players[&7];

    let next_attempt = auth(7, 10);
    assert_eq!(
        authority.admit(replacement, 10, &next_attempt),
        Err(Refusal::Overflow)
    );
    assert_eq!(authority.peers.len(), 1);
    assert_eq!(authority.identity(original), Some(current));
    assert_eq!(authority.identity(replacement), None);
    assert_eq!(authority.owner(), Some(7));
    assert_eq!(authority.intents.get(&7), Some(&-1));
    assert_eq!(authority.revision(), revision);
    assert_eq!(authority.pending.as_ref(), Some(&pending));
    assert_eq!(authority.players.len(), 1);
    assert_eq!(authority.players[&7].owner, player.owner);
    assert_eq!(authority.players[&7].generation, player.generation);
    assert_eq!(authority.players[&7].steps, player.steps);
    assert_eq!(authority.players[&7].hits, player.hits);
    assert!(authority.admission.is_current(7, current.attempt));
    assert!(!authority.admission.is_current(7, 10));

    // Restore the fixture-only overflow counter. Retrying the same attempt
    // proves the refused attempt did not consume a ledger slot or generation.
    authority.players.get_mut(&7).unwrap().generation = u32::MAX - 1;
    let admitted = authority.admit(replacement, 10, &next_attempt).unwrap();
    assert_eq!(admitted.generation, current.generation + 1);
    assert_eq!(admitted.replaced_attempt, Some(current.attempt));
    assert_eq!(authority.identity(original), None);
    assert_eq!(authority.identity(replacement), Some(admitted));
    assert!(authority.admission.is_current(7, admitted.attempt));
}
