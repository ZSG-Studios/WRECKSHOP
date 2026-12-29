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

    let mut exits = 0;
    for _ in 0..10 {
        assert!(app.world_mut().resource_mut::<Lane>().queue_step(1));
        advance(&mut app, 1);
        let contact = current(&app);
        assert!(!contact.began);
        exits += u32::from(contact.ended);
    }
    assert_eq!(exits, 1);
    assert_eq!(current(&app), Contact::default());
}
