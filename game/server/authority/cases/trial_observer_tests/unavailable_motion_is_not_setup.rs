#[test]
fn unavailable_motion_is_not_setup() {
    let context = OrdinaryContext {
        peer: Entity::PLACEHOLDER,
        reliable: false,
    };
    let ApplicationInput::Motion(actual_kind, actual) = from_application(
        GameplayInput::Motion(
            AppendKind::Original,
            TrialCarrier::EvidenceUnavailable(intent()),
        ),
        context,
    ) else {
        panic!("missing evidence changed the actual variant")
    };
    assert_eq!(*actual.carrier.intent(), intent());
    assert!(actual.carrier.provenance().is_none());
    assert_eq!(actual_kind, AppendKind::Original);
    assert_eq!(actual.context.peer, context.peer);
    assert_eq!(actual.context.reliable, context.reliable);
}
