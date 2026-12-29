#[test]
fn accepted_window_installs_one_game_after_registration() {
    use crate::{
        runtime::launch::gameplay::{AnchorSource, HostStartup, Mode, Proposal},
        server::live::gameplay::SelectedGame,
        shared::trial::{TrialApplication, timeline::Leg},
    };
    let nz = |n| std::num::NonZeroU64::new(n).unwrap();
    let source = AnchorSource {
        run: nz(1),
        session: nz(2),
        host_process: nz(3),
        worker_process: nz(4),
        tick: nz(100),
        source_sequence: nz(5),
    };
    for (leg, mode, other) in [
        (Leg::Zero, Mode::Zero, Mode::Impaired),
        (Leg::Impaired, Mode::Impaired, Mode::Zero),
    ] {
        let proposal = Proposal {
            mode,
            source,
            anchor_tick: 500,
            segment_tick: 1312,
            final_tick: 1369,
        };
        let mut app = App::new();
        app.add_plugins((
            MinimalPlugins,
            TransformPlugin,
            bevy::state::app::StatesPlugin,
        ));
        register_gameplay_host(&mut app, leg).unwrap();
        assert!(register_gameplay_host(&mut app, leg).is_err());
        let world = app.world_mut();
        assert!(!world.contains_resource::<SelectedGame>());
        let mut wrong = HostStartup::unarmed(other);
        assert!(
            wrong
                .bind(
                    Proposal {
                        mode: other,
                        ..proposal
                    },
                    source,
                    300,
                    101,
                    |b| bind_gameplay_host(world, b)
                )
                .is_err()
        );
        assert!(!world.contains_resource::<SelectedGame>());
        assert_eq!(world.resource::<TrialApplication>().segment_tick(), None);
        let mut startup = HostStartup::unarmed(mode);
        let accepted = startup
            .bind(proposal, source, 300, 101, |b| bind_gameplay_host(world, b))
            .unwrap();
        assert!(world.contains_resource::<SelectedGame>());
        assert!(bind_gameplay_host(world, accepted).is_err());
        assert_eq!(
            world.resource::<TrialApplication>().segment_tick(),
            Some(1312)
        );
    }
}
