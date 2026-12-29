#[test]
fn local_timeline_shift_preserves_input_cue_and_next_confirmation() {
    let mut app = App::new();
    app.add_plugins((TimePlugin, StatesPlugin));
    crate::client::networking(&mut app);
    super::super::install(&mut app, true, false, None);
    app.insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO))
        .init_resource::<ButtonInput<KeyCode>>()
        .add_message::<WindowCloseRequested>()
        .add_message::<RequestRedraw>()
        .add_message::<InputIntent>()
        .add_message::<InputOutcome>()
        .add_message::<Observation>()
        .add_message::<ContactCue>();
    app.finish();
    app.cleanup();

    let baseline = ConfirmedState {
        tick: 100,
        body_id: 1,
        position_mm: [-100, 0, 0],
        owner: Some(7),
        revision: 1,
        contacts: 0,
    };
    let next = ConfirmedState {
        tick: 101,
        position_mm: [-90, 0, 0],
        revision: 2,
        contacts: 1,
        ..baseline
    };
    let final_state = ConfirmedState { tick: 102, ..next };
    offer(&mut app, super::super::ViewAction::Begin);
    confirm(&mut app, baseline, true);
    app.update();

    let cue = ContactCue {
        epoch: 8,
        tick: 101,
        id: 12,
    };
    confirm(&mut app, next, false);
    app.world_mut()
        .resource_mut::<Messages<ContactCue>>()
        .write(cue);
    offer(&mut app, super::super::ViewAction::Move(1));
    app.update();
    let issued: Vec<_> = app
        .world_mut()
        .resource_mut::<Messages<InputIntent>>()
        .drain()
        .collect();
    assert_eq!(
        issued,
        [InputIntent {
            epoch: 8,
            sequence: 1,
            target_tick: 107,
            action: Action::Move(1)
        }]
    );
    let applied: Vec<_> = app
        .world_mut()
        .resource_mut::<Messages<super::super::session::AppliedCue>>()
        .drain()
        .map(|event| event.0)
        .collect();
    assert_eq!(applied, [cue]);

    let before = app.world().resource::<LocalTimeline>().tick().0;
    app.world_mut().trigger(LocalTimelineShift { delta: 3 });
    assert_eq!(app.world().resource::<LocalTimeline>().tick().0, before + 3);

    confirm(&mut app, next, false);
    app.world_mut()
        .resource_mut::<Messages<ContactCue>>()
        .write(cue);
    offer(&mut app, super::super::ViewAction::Move(1));
    app.update();
    assert!(
        app.world_mut()
            .resource_mut::<Messages<InputIntent>>()
            .drain()
            .next()
            .is_none()
    );
    assert!(
        app.world_mut()
            .resource_mut::<Messages<super::super::session::AppliedCue>>()
            .drain()
            .next()
            .is_none()
    );

    confirm(&mut app, final_state, false);
    app.update();
    let view = app.world().resource::<super::super::ViewState>();
    assert_eq!(view.confirmed, Some(final_state));
    assert_eq!(view.cue_id, Some(cue.id));
    assert_eq!(app.world().resource::<Session>().sequence, 1);
}
