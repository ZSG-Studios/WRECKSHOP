#[test]
fn lane_marks_only_real_transform_and_visibility_changes() {
    let mut app = App::new();
    app.add_plugins((
        TaskPoolPlugin::default(),
        AssetPlugin::default(),
        MeshPlugin,
        TransformPlugin,
        VisibilityPlugin,
    ))
    .insert_resource(Time::<Real>::default())
    .insert_resource(initial_view())
    .init_resource::<ContactFlash>()
    .init_resource::<Changes>()
    .add_systems(
        Update,
        (
            super::super::hud::update_contact_flash,
            update,
            observe_changes,
        )
            .chain(),
    );

    let camera = app
        .world_mut()
        .spawn((LaneCamera, Transform::IDENTITY))
        .id();
    let track = app
        .world_mut()
        .spawn((Track, Transform::IDENTITY, Visibility::Hidden))
        .id();
    let sensor = app
        .world_mut()
        .spawn((
            SensorCue,
            Transform::IDENTITY,
            Visibility::Hidden,
            ChildOf(track),
        ))
        .id();
    let body = app
        .world_mut()
        .spawn((
            SharedBody,
            Transform::from_scale(Vec3::splat(2.0)),
            Visibility::Hidden,
        ))
        .id();
    let locator = app
        .world_mut()
        .spawn((
            Transform::from_translation(Vec3::Y),
            Visibility::Inherited,
            ChildOf(body),
        ))
        .id();

    app.update(); // Prime the persistent queries past component additions.
    app.update();
    assert_changes(&app, &[], &[]);
    assert!(app.world().get::<InheritedVisibility>(track).unwrap().get());
    assert!(
        !app.world()
            .get::<InheritedVisibility>(sensor)
            .unwrap()
            .get()
    );

    app.world_mut()
        .resource_mut::<ViewState>()
        .confirmed
        .as_mut()
        .unwrap()
        .tick += 1;
    app.update();
    assert_changes(&app, &[], &[]);

    // Smallest representable increase from 1 m, without a confirmed-state change.
    let moved_x = f32::from_bits(1.0_f32.to_bits() + 1);
    app.world_mut().resource_mut::<ViewState>().position_m.x = moved_x;
    app.update();
    assert_changes(&app, &[body], &[]);
    assert_eq!(
        app.world().get::<Transform>(body).unwrap().scale,
        Vec3::splat(2.0)
    );
    assert_eq!(
        app.world()
            .get::<GlobalTransform>(locator)
            .unwrap()
            .translation(),
        Vec3::new(moved_x, 2.0, 0.0)
    );

    let old_camera = *app.world().get::<GlobalTransform>(camera).unwrap();
    app.world_mut().resource_mut::<ViewState>().camera_yaw = 0.25;
    app.update();
    assert_changes(&app, &[camera], &[]);
    let new_camera = app.world().get::<GlobalTransform>(camera).unwrap();
    assert!(new_camera.translation().x > old_camera.translation().x);
    assert_ne!(
        new_camera.compute_transform().rotation,
        old_camera.compute_transform().rotation
    );

    app.world_mut().resource_mut::<ViewState>().cue_id = Some(1);
    app.update();
    assert_changes(&app, &[], &[sensor]);
    assert_eq!(
        app.world().get::<Visibility>(sensor),
        Some(&Visibility::Inherited)
    );
    assert!(
        app.world()
            .get::<InheritedVisibility>(sensor)
            .unwrap()
            .get()
    );

    app.world_mut()
        .resource_mut::<Time<Real>>()
        .advance_by(Duration::from_secs(1));
    app.update();
    assert_changes(&app, &[], &[sensor]);
    assert!(
        !app.world()
            .get::<InheritedVisibility>(sensor)
            .unwrap()
            .get()
    );

    app.world_mut().resource_mut::<ViewState>().confirmed = None;
    app.update();
    assert_changes(&app, &[], &[body]);
    assert!(
        !app.world()
            .get::<InheritedVisibility>(locator)
            .unwrap()
            .get()
    );
    assert_eq!(
        app.world().get::<Transform>(body).unwrap().translation.x,
        moved_x
    );

    app.world_mut().resource_mut::<ViewState>().screen = Screen::Waiting;
    app.update();
    assert_changes(&app, &[], &[track]);
    assert!(!app.world().get::<InheritedVisibility>(track).unwrap().get());

    app.update();
    assert_changes(&app, &[], &[]);
}
