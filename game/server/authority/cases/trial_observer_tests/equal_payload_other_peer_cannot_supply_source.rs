#[test]
fn equal_payload_other_peer_cannot_supply_source() {
    let (mut fixture, item) = released();
    let mut other = raw();
    let mut world = bevy::prelude::World::new();
    other.peer = world.spawn_empty().id();
    assert_ne!(other.peer, item.value.context.peer);
    let record = observe_collect(
        &mut fixture,
        Leg::Zero,
        CallbackValue::Released(&item),
        T,
        Some(stamp(6, T)),
        Some(other),
    );
    assert!(record.observed.source.is_none());
    assert!(matches!(
        record.provenance,
        TrialCallbackProvenance::Unavailable
    ));
}
