#[test]
fn selected_success_digest_is_consumed_source() {
    use crate::shared::networking::{ConfirmedState, ContactCue, InputOutcome, Observation};
    use bevy::window::{RequestRedraw, WindowCloseRequested};
    use sha2::{Digest, Sha256};
    let source = "1 2 take\n2 3 right\n";
    let parsed = Script::parse_observed_source(source).unwrap();
    let expected: [u8; 32] = Sha256::digest(source.as_bytes()).into();
    assert_eq!(parsed.parsed_source_digest(), Some(expected));

    let mut line = None;
    let ordinary =
        Script::parse_movement_source(source, true, |value| line = Some(value.to_owned())).unwrap();
    assert_eq!(ordinary.0.len(), parsed.0.len());
    assert_eq!(ordinary.parsed_source_digest(), None);
    let line = line.unwrap();
    let sha256 = line.strip_prefix("movement_script_loaded sha256=").unwrap();
    assert_eq!(sha256.len(), 64);
    assert!(
        sha256
            .bytes()
            .all(|byte| matches!(byte, b'0'..=b'9' | b'A'..=b'F'))
    );
    for (index, byte) in expected.into_iter().enumerate() {
        assert_eq!(
            u8::from_str_radix(&sha256[index * 2..index * 2 + 2], 16),
            Ok(byte)
        );
    }

    let mut app = App::new();
    app.init_resource::<Time<Real>>()
        .init_resource::<ButtonInput<KeyCode>>()
        .add_message::<AppExit>()
        .add_message::<WindowCloseRequested>()
        .add_message::<RequestRedraw>()
        .add_message::<Observation>()
        .add_message::<InputOutcome>()
        .add_message::<ContactCue>()
        .add_message::<InputIntent>();
    super::super::install(&mut app, true, true, Some(ordinary));
    app.world_mut().spawn((
        Window {
            focused: true,
            ..default()
        },
        PrimaryWindow,
    ));
    app.world_mut()
        .resource_mut::<ButtonInput<KeyCode>>()
        .press(KeyCode::KeyA);

    for (tick, target_tick, action) in [(1, 2, Action::Take), (2, 3, Action::Move(1))] {
        if tick == 2 {
            app.world_mut()
                .resource_mut::<ButtonInput<KeyCode>>()
                .press(KeyCode::Escape);
        }
        app.world_mut()
            .resource_mut::<Messages<Observation>>()
            .write(Observation {
                epoch: 8,
                baseline: tick == 1,
                state: ConfirmedState {
                    tick,
                    body_id: 1,
                    position_mm: [0, 0, 0],
                    owner: None,
                    revision: 0,
                    contacts: 0,
                },
            });
        app.update();
        let intents: Vec<_> = app
            .world_mut()
            .resource_mut::<Messages<InputIntent>>()
            .drain()
            .collect();
        assert_eq!(
            intents,
            [InputIntent {
                epoch: 8,
                sequence: tick,
                target_tick,
                action,
            }]
        );
        assert!(app.should_exit().is_none());
    }

    app.update();
    assert!(app.world().resource::<Messages<InputIntent>>().is_empty());
    assert!(app.should_exit().is_none());
}
