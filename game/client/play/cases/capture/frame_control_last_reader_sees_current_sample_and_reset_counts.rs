#[test]
fn frame_control_last_reader_sees_current_sample_and_reset_counts() {
    let confirmed = ConfirmedState {
        tick: 30,
        body_id: 1,
        position_mm: [-100, 0, 0],
        owner: Some(5),
        revision: 3,
        contacts: 0,
    };
    let mut app = App::new();
    app.add_plugins((TimePlugin, FrameCountPlugin))
        .insert_resource(Time::<Fixed>::from_duration(Duration::from_millis(10)))
        .insert_resource(TimeUpdateStrategy::ManualDuration(Duration::ZERO))
        .insert_resource(initial_view(confirmed))
        .init_resource::<Session>()
        .init_resource::<AppliedEvents>()
        .init_resource::<ObservedFrames>()
        .add_systems(First, begin)
        .add_systems(Update, record_fixture_applications)
        .add_systems(Last, assert_current_sample.after(FrameControlSampleSet));
    app.world_mut().resource_mut::<Session>().epoch = Some(8);
    let (handoff, _receiver) = mpsc::sync_channel(1);
    app.insert_resource(Capture {
        recorder: None,
        handoff,
        frame_control: Some(FrameControlCounters::default()),
        clock: None,
        frame: 0,
        first: None,
        interval: None,
        input_sample: None,
        frame_row: None,
    });
    install_frame_control(&mut app);
    assert!(!app.world().contains_resource::<FrameControlSample>());

    app.update();
    update_frame(&mut app, 25, 1, 3);
    update_frame(&mut app, 0, 0, 0);
    update_frame(&mut app, 5, 2, 0);

    let observed = &app.world().resource::<ObservedFrames>().0;
    let counters: Vec<_> = observed
        .iter()
        .map(|frame| {
            (
                frame.pf1_frame,
                frame.fixed_visits,
                frame.applied_samples,
                frame.applied_cues,
            )
        })
        .collect();
    assert_eq!(
        counters,
        [(1, 0, 0, 0), (2, 2, 1, 3), (3, 0, 0, 0), (4, 1, 2, 0)]
    );
    assert!(
        observed
            .windows(2)
            .all(|pair| pair[0].bevy_frame + 1 == pair[1].bevy_frame)
    );
    assert!(
        observed
            .iter()
            .all(|frame| frame.epoch == Some(8) && frame.confirmed == Some(confirmed))
    );
}
