#[test]
fn unavailable_motion_retains_the_actual_original_or_retry_kind() {
    for kind in [AppendKind::Original, AppendKind::Retry] {
        let context = OrdinaryContext {
            peer: Entity::PLACEHOLDER,
            reliable: false,
        };
        let ApplicationInput::Motion(actual_kind, value) = from_application(
            GameplayInput::Motion(kind, TrialCarrier::EvidenceUnavailable(intent())),
            context,
        ) else {
            panic!("missing lineage changed the actual application route")
        };
        assert_eq!(actual_kind, kind);
        assert_eq!(*value.carrier.intent(), intent());
        assert!(value.carrier.provenance().is_none());
        assert_eq!(value.context.peer, context.peer);
        assert_eq!(value.context.reliable, context.reliable);
    }
}
