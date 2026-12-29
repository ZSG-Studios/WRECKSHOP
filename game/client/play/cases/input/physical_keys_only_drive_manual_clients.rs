#[test]
fn physical_keys_only_drive_manual_clients() {
    for (movement, supervised, scripted) in [
        (true, true, false),
        (true, false, true),
        (true, true, true),
        (true, false, false),
        (false, true, false),
        (false, false, false),
    ] {
        let mut app = App::new();
        let script = scripted.then(|| {
            Script(
                VecDeque::new(),
                #[cfg(all(windows, debug_assertions))]
                None,
            )
        });
        let mut time = Time::<Real>::default();
        time.advance_by(std::time::Duration::from_millis(16));
        app.insert_resource(time)
            .insert_resource(ViewState {
                screen: if movement {
                    Screen::Movement
                } else {
                    Screen::Blank
                },
                ..default()
            })
            .insert_resource(Controls::new(movement, supervised, script))
            .init_resource::<ButtonInput<KeyCode>>()
            .add_message::<ViewAction>()
            .add_systems(Update, collect);
        app.world_mut().spawn((
            Window {
                focused: true,
                ..default()
            },
            PrimaryWindow,
        ));
        let mut keys = app.world_mut().resource_mut::<ButtonInput<KeyCode>>();
        for key in [
            KeyCode::Enter,
            KeyCode::KeyJ,
            KeyCode::KeyO,
            KeyCode::Space,
            KeyCode::KeyD,
        ] {
            keys.press(key);
        }
        app.update();
        let actions = app
            .world_mut()
            .resource_mut::<Messages<ViewAction>>()
            .drain()
            .collect::<Vec<_>>();
        if !movement && supervised {
            assert!(actions.is_empty());
        } else if !movement {
            assert!(matches!(
                actions.as_slice(),
                [
                    ViewAction::Begin,
                    ViewAction::Orbit { .. },
                    ViewAction::Zoom(_)
                ]
            ));
        } else if supervised || scripted {
            assert!(matches!(actions.as_slice(), [ViewAction::Begin]));
        } else {
            assert!(matches!(
                actions.as_slice(),
                [
                    ViewAction::Begin,
                    ViewAction::Orbit { .. },
                    ViewAction::Zoom(_),
                    ViewAction::Take,
                    ViewAction::Move(1)
                ]
            ));
        }
        app.world_mut()
            .resource_mut::<ButtonInput<KeyCode>>()
            .press(KeyCode::Escape);
        app.update();
        let actions = app
            .world_mut()
            .resource_mut::<Messages<ViewAction>>()
            .drain()
            .collect::<Vec<_>>();
        if supervised || scripted {
            assert!(actions.is_empty());
        } else {
            assert!(matches!(actions.as_slice(), [ViewAction::Quit]));
        }
    }
}
