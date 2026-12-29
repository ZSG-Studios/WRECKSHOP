#[test]
fn full_display_refuses_different_run_viewer_and_exclusive_fence() {
    let mut host = scheduled_host();
    update_clock(&mut host, 17);
    let id = |n| NonZeroU64::new(n).unwrap();
    let settings = FullDisplaySettings {
        run: "full".into(),
        session: "session".into(),
        host: id(11),
        viewer_b: id(52),
        anchor: id(1),
        fences: [1281, 1361, 1441],
        trigger_ticks: [1241, 1321, 1401],
    };
    let admission = |run: &str, player| FullDisplayAdmission {
        run: run.into(),
        session: settings.session.clone(),
        host: settings.host,
        player: id(player),
        tick: id(1),
        sequence: id(12),
    };
    let world = host.world_mut();
    assert!(
        FullDisplaySettings::bind(world, &settings, settings.clone(), admission("other", 52))
            .is_err()
    );
    assert!(
        FullDisplaySettings::bind(world, &settings, settings.clone(), admission("full", 7))
            .is_err()
    );
    let mut late = settings.clone();
    late.trigger_ticks[0] = 1280;
    assert!(
        FullDisplaySettings::bind(world, &late, late.clone(), admission("full", 52)).is_err()
    );
    assert!(advance_full_display(world).unwrap().is_none());
    FullDisplaySettings::bind(world, &settings, settings.clone(), admission("full", 52))
        .unwrap();
    assert!(advance_full_display(world).unwrap().is_none());
    assert!(
        FullDisplaySettings::bind(world, &settings, settings.clone(), admission("full", 52))
            .is_err()
    );
}
