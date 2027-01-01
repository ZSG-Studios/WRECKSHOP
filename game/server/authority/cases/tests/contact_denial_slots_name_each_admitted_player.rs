#[cfg(all(windows, debug_assertions))]
#[test]
fn contact_denial_slots_name_each_admitted_player() {
    use super::contact_denial_slots::SlotObservationSelection;
    use lightyear::prelude::PeerId;

    let mut a = Authority::new(SessionPolicy(7));
    assert!(a.select_slot_observation(SlotObservationSelection::ContactDenial));
    let mut world = World::new();
    let peers = [world.spawn_empty().id(), world.spawn_empty().id()];
    a.admit(peers[0], 9, &auth(7, 9)).unwrap();
    a.admit(peers[1], 10, &auth(8, 10)).unwrap();
    let slot = |a: &Authority, peer, remote| match a
        .contact_denial_slot_fact(peer, 1, PeerId::Netcode(remote))
    {
        Some(crate::server::live::AuthorityFact::GamePlayerSlot { slot, player, .. }) => {
            (player, slot)
        }
        _ => panic!("admitted player has no slot fact"),
    };
    assert_eq!(slot(&a, peers[0], 9), (7, 1));
    assert_eq!(slot(&a, peers[1], 10), (8, 2));
    a.renew_worker_generation().unwrap();
    assert_eq!(slot(&a, peers[0], 9), (7, 1));
    assert_eq!(slot(&a, peers[1], 10), (8, 2));
}
