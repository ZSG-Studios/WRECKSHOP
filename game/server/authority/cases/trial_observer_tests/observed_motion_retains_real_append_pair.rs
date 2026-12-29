#[test]
fn observed_motion_retains_real_append_pair() {
    let mut formation = FormationSource::<15>::new();
    let root = formation.form_result(0, intent(), T - 4).unwrap();
    for kind in [AppendKind::Original, AppendKind::Retry] {
        let carrier = formation.begin(intent(), Some(root), kind);
        let before = carrier.provenance().unwrap();
        let context = OrdinaryContext {
            peer: Entity::PLACEHOLDER,
            reliable: false,
        };
        let ApplicationInput::Motion(actual_kind, actual) =
            from_application(GameplayInput::Motion(kind, carrier), context)
        else {
            panic!("append was relabeled")
        };
        assert_eq!(actual.carrier.provenance(), Some(before));
        assert_eq!(actual_kind, kind);
        assert_eq!(*actual.carrier.intent(), intent());
    }
    // Value projection is not an append completion or delivery acknowledgement.
    assert!(
        formation
            .ledger()
            .attempts()
            .all(|a| a.completion.is_none())
    );
}
