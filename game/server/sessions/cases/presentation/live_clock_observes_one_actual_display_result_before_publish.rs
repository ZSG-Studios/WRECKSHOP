#[test]
fn live_clock_observes_one_actual_display_result_before_publish() {
    for applied in [true, false] {
        let mut host = scheduled_host();
        let viewer = NonZeroU64::new(52).unwrap();
        let anchor = NonZeroU64::new(1).unwrap();
        update_clock(&mut host, 17);
        let world = host.world_mut();
        bind(world, viewer, anchor).unwrap();
        assert!(bind(world, NonZeroU64::new(7).unwrap(), anchor).is_err());
        let transition = DisplayTransition {
            step: DisplayStep::HidePosition,
            tick: 3,
        };
        stage(world, transition).unwrap();
        if !applied {
            world.remove_resource::<ViewerPresentation>();
        }
        let mut cursor = world
            .resource::<Messages<AuthorityFact>>()
            .get_cursor_current();
        update_clock(&mut host, 17);
        assert_eq!(
            observed(host.world()),
            Some(DisplayObservation::NoTransition)
        );
        update_clock(&mut host, 17);
        let expected = if applied {
            DisplayObservation::Applied(transition)
        } else {
            DisplayObservation::Missed(transition)
        };
        assert_eq!(observed(host.world()), Some(expected));
        assert_eq!(
            host.world().resource::<BeforePublish>().0,
            Some((3, expected))
        );
        let facts: Vec<_> = cursor
            .read(host.world().resource::<Messages<AuthorityFact>>())
            .collect();
        assert!(matches!(facts.as_slice(), [AuthorityFact::ViewerDisplay {
            player: 52, anchor_tick: 1, step: "hidePosition", target_tick: 3, tick: 3, applied: actual,
        }] if *actual == applied));
        update_clock(&mut host, 17);
        assert_eq!(observed(host.world()), Some(expected));
        assert_eq!(
            cursor
                .read(host.world().resource::<Messages<AuthorityFact>>())
                .count(),
            0
        );
    }
}
