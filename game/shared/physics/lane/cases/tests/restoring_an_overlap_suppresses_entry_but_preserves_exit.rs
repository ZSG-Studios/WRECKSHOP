#[test]
fn restoring_an_overlap_suppresses_entry_but_preserves_exit() {
    let mut app = headless(0, true, true);
    {
        let mut lane = app.world_mut().resource_mut::<Lane>();
        lane.seed_overlap_on_next_tick();
        assert!(!lane.queue_step(1));
    }
    advance(&mut app, 1);
    let current = |app: &App| app.world().resource::<Lane>().contact();
    assert_eq!(
        current(&app),
        Contact {
            overlapping: true,
            ..default()
        }
    );
    advance(&mut app, 4);
    assert_eq!(
        current(&app),
        Contact {
            overlapping: true,
            ..default()
        }
    );

    for step in 1..=10 {
        let before_mm = (step - 1) * 10;
        let after_mm = step * 10;
        assert_eq!(app.world().resource::<Lane>().x_mm(), before_mm);
        assert!(app.world_mut().resource_mut::<Lane>().queue_step(1));
        advance(&mut app, 1);

        let world = app.world();
        let lane = world.resource::<Lane>();
        assert_eq!(lane.x_mm(), after_mm);
        let body = world.get::<Transform>(lane.body).unwrap();
        assert!((body.translation.x * 1_000.0 - after_mm as f32).abs() < 0.001);
        // The overlap is sampled at the start pose. The first outside sample
        // is 80 mm, so the exit belongs to the step that commits 90 mm.
        assert_eq!(
            lane.contact(),
            Contact {
                began: false,
                ended: before_mm == 80,
                overlapping: before_mm < 80,
            },
            "restored contact sampled at {before_mm} mm and committed at {after_mm} mm"
        );
    }
    advance(&mut app, 1);
    assert_eq!(app.world().resource::<Lane>().x_mm(), 100);
    assert_eq!(current(&app), Contact::default());
}
