#[test]
fn hud_rejects_stale_confirmation_without_dirtying_unchanged_labels() {
    use crate::shared::networking::ConfirmedState;

    #[derive(Resource, Default)]
    struct Changes(Vec<(Entity, [bool; 3])>);

    fn observe(
        mut changes: ResMut<Changes>,
        labels: Query<(Entity, Ref<Text>, Ref<Node>, Ref<Label>)>,
    ) {
        changes.0 = labels
            .iter()
            .map(|(entity, text, node, label)| {
                (entity, [text.is_changed(), node.is_changed(), label.is_changed()])
            })
            .collect();
    }

    fn assert_readout(app: &App, entity: Entity, text: &str, display: Display, changed: [bool; 3]) {
        let world = app.world();
        assert_eq!(world.get::<Text>(entity).unwrap().0, text);
        assert_eq!(world.get::<Node>(entity).unwrap().display, display);
        assert!(world.resource::<Changes>().0.contains(&(entity, changed)));
    }

    let mut app = App::new();
    app.insert_resource(ViewState {
        screen: Screen::Movement,
        confirmed: Some(ConfirmedState {
            tick: 42,
            body_id: 1,
            position_mm: [-100, 0, 0],
            owner: Some(7),
            revision: 3,
            contacts: 2,
        }),
        ..default()
    })
    .init_resource::<ContactFlash>()
    .init_resource::<Changes>()
    .add_systems(Update, (update, observe).chain());

    let [tick, owner, contact] = [Readout::Confirmation, Readout::Ownership, Readout::Contact]
        .map(|readout| {
            app.world_mut()
                .spawn((
                    readout,
                    Label,
                    Text::new(""),
                    Node {
                        display: Display::None,
                        ..default()
                    },
                ))
                .id()
        });
    let movement = [
        (tick, "Confirmed tick 42 | X -100 mm"),
        (owner, "Controller | Player 7"),
        (contact, "Confirmed sensor entries | 2"),
    ];
    app.update();
    for (entity, text) in movement {
        assert_readout(&app, entity, text, Display::Flex, [true; 3]);
    }

    app.update();
    for (entity, text) in movement {
        assert_readout(&app, entity, text, Display::Flex, [false; 3]);
    }

    // A real text change refreshes accessibility without dirtying layout.
    app.world_mut()
        .resource_mut::<ViewState>()
        .confirmed
        .as_mut()
        .unwrap()
        .owner = None;
    app.update();
    assert_readout(&app, tick, movement[0].1, Display::Flex, [false; 3]);
    assert_readout(
        &app,
        owner,
        "Controller | Unclaimed",
        Display::Flex,
        [true, false, true],
    );
    assert_readout(&app, contact, movement[2].1, Display::Flex, [false; 3]);

    // A retained confirmation is insufficient to display Movement HUD fields.
    app.world_mut().resource_mut::<ViewState>().screen = Screen::Waiting;
    app.update();
    assert!(app.world().resource::<ViewState>().confirmed.is_some());
    for (entity, _) in movement {
        assert_readout(&app, entity, "", Display::None, [true; 3]);
    }

    app.update();
    for (entity, _) in movement {
        assert_readout(&app, entity, "", Display::None, [false; 3]);
    }
}
