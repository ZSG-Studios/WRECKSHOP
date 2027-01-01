#[test]
fn local_exit_precedes_paired_release() {
    use crate::shared::networking::{ContactCue, InputIntent, InputOutcome, Observation};
    use bevy::window::{RequestRedraw, WindowCloseRequested};
    use lightyear::prelude::client::NetcodeClient;

    let mut app = App::new();
    app.init_resource::<Time<Real>>()
        .init_resource::<ButtonInput<KeyCode>>()
        .add_message::<RequestRedraw>()
        .add_message::<WindowCloseRequested>()
        .add_message::<Observation>()
        .add_message::<InputOutcome>()
        .add_message::<ContactCue>()
        .add_message::<InputIntent>();
    super::super::play::install(&mut app, true, true, None);
    let primary = app.world_mut().spawn((Window::default(), PrimaryWindow)).id();
    let entity = app.world_mut().spawn_empty().id();
    app.insert_resource(SubmittedFrame(Arc::new(AtomicBool::new(true))))
        .insert_resource(Pending {
            selection: Selection {
                ready: PathBuf::new(),
                release: PathBuf::new(),
                connecting: PathBuf::new(),
                marker: marker_text(70, 70, "B", 73, 1234),
                #[cfg(all(
                    windows,
                    debug_assertions,
                    not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))
                ))]
                layout_role: None,
            },
            phase: Phase::WaitingForRelease,
            entity,
            server: SocketAddr::from(([127, 0, 0, 1], 1)),
            connection_file: PathBuf::new(),
        })
        .add_systems(Update, advance.after(super::super::play::ClientPresentation));
    app.world_mut()
        .resource_mut::<Messages<WindowCloseRequested>>()
        .write(WindowCloseRequested { window: primary });
    app.update();

    assert_eq!(app.world().resource::<Pending>().phase, Phase::Finished);
    assert_eq!(app.should_exit(), Some(AppExit::Success));
    assert!(app.world().get_entity(entity).is_ok());
    assert!(app.world().get::<NetcodeClient>(entity).is_none());
}
