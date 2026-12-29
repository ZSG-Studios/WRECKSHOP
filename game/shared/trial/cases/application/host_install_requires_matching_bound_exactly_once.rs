#[test]
fn host_install_requires_matching_bound_exactly_once() {
    use crate::runtime::launch::gameplay::{AnchorSource, HostStartup, Mode, Proposal};
    use std::num::NonZeroU64;
    let nz = |n| NonZeroU64::new(n).unwrap();
    let source = AnchorSource {
        run: nz(1),
        session: nz(2),
        host_process: nz(3),
        worker_process: nz(4),
        tick: nz(100),
        source_sequence: nz(5),
    };
    let proposal = Proposal {
        mode: Mode::Zero,
        source,
        anchor_tick: 400,
        segment_tick: 1212,
        final_tick: 1269,
    };
    let mut app = App::new();
    register_trial_host(&mut app, Leg::Zero).unwrap();
    assert!(register_trial_host(&mut app, Leg::Impaired).is_err());
    let mut selected = app.world_mut().resource_mut::<TrialApplication>();
    assert_eq!(selected.schema(), 3);
    assert_eq!(selected.segment_tick(), None);
    let mut wrong = HostStartup::unarmed(Mode::Impaired);
    assert!(
        wrong
            .bind(
                Proposal {
                    mode: Mode::Impaired,
                    ..proposal
                },
                source,
                300,
                101,
                |b| selected.bind(b)
            )
            .is_err()
    );
    let mut startup = HostStartup::unarmed(Mode::Zero);
    assert!(
        startup
            .bind(
                Proposal {
                    final_tick: 1268,
                    ..proposal
                },
                source,
                300,
                101,
                |b| selected.bind(b)
            )
            .is_err()
    );
    assert_eq!(selected.segment_tick(), None);
    let accepted = startup
        .bind(proposal, source, 300, 101, |b| selected.bind(b))
        .unwrap();
    assert!(selected.bind(accepted).is_err());
    assert_eq!(selected.segment_tick(), Some(1212));
}
