#[test]
fn wrong_action_or_tick_never_supplies_applied_lineage() {
    for change_tick in [false, true] {
        let (mut fixture, item) = released();
        let mut wrong = raw();
        if change_tick {
            wrong.collected_tick += 1;
        } else {
            wrong.action = Action::Move(-1);
        }
        let record = observe_collect(
            &mut fixture,
            Leg::Zero,
            CallbackValue::Released(&item),
            T,
            Some(stamp(6, T)),
            Some(wrong),
        );
        assert!(record.observed.source.is_none());
        assert!(matches!(
            record.provenance,
            TrialCallbackProvenance::Unavailable
        ));
        assert_eq!(*item.value.carrier.intent(), intent());
    }
}
