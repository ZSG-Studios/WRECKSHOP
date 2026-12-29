//! Explicit selection by the development app factory before role systems run.
use super::{TRIAL_SCHEMA, timeline::Leg, trial_ledger::FINAL_OFFSET};
use bevy::prelude::{App, Resource};

#[derive(Resource)]
pub(crate) struct TrialApplication {
    schema: u32,
    leg: Leg,
    segment_tick: Option<u64>,
}

impl TrialApplication {
    pub(crate) fn schema(&self) -> u32 {
        self.schema
    }
    pub(crate) fn leg(&self) -> Leg {
        self.leg
    }
    pub(crate) fn segment_tick(&self) -> Option<u64> {
        self.segment_tick
    }
}

#[cfg(feature = "server")]
pub(crate) fn register_trial_host(app: &mut App, leg: Leg) -> Result<(), &'static str> {
    if app.world().contains_resource::<TrialApplication>() {
        return Err("gameplay trial already registered");
    }
    app.insert_resource(TrialApplication {
        schema: TRIAL_SCHEMA,
        leg,
        segment_tick: None,
    });
    Ok(())
}

#[cfg(feature = "server")]
impl TrialApplication {
    pub(crate) fn bind(
        &mut self,
        choice: crate::runtime::launch::gameplay::Bound,
    ) -> Result<(), &'static str> {
        use crate::runtime::launch::gameplay::Mode;
        let proposal = choice.proposal();
        let leg = match proposal.mode {
            Mode::Zero => Leg::Zero,
            Mode::Impaired => Leg::Impaired,
        };
        if self.segment_tick.is_some() || self.leg != leg {
            return Err("trial already bound or selected leg differs");
        }
        // Only HostStartup can construct Bound after the checked window and lead.
        self.segment_tick = Some(proposal.segment_tick);
        Ok(())
    }
}

/// The caller supplies the already resolved segment T, once per selected app.
#[cfg(any(feature = "client", test))]
pub(crate) fn register_trial(
    app: &mut App,
    leg: Leg,
    segment_tick: u64,
) -> Result<(), &'static str> {
    if app.world().contains_resource::<TrialApplication>() {
        return Err("gameplay trial already registered");
    }
    if segment_tick <= 4 || segment_tick.checked_add(FINAL_OFFSET).is_none() {
        return Err("gameplay trial segment cannot cover the fixture");
    }
    app.insert_resource(TrialApplication {
        schema: TRIAL_SCHEMA,
        leg,
        segment_tick: Some(segment_tick),
    });
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn explicit_legs_bind_selected_version_and_segment_once() {
        for leg in [Leg::Zero, Leg::Impaired] {
            let mut app = App::new();
            assert!(!app.world().contains_resource::<TrialApplication>());
            register_trial(&mut app, leg, 1000).unwrap();
            assert_eq!(
                register_trial(&mut app, Leg::Zero, 2000),
                Err("gameplay trial already registered")
            );
            let selected = app.world().resource::<TrialApplication>();
            #[cfg(feature = "test-incompatible-client")]
            assert_eq!(selected.schema(), 4);
            #[cfg(not(feature = "test-incompatible-client"))]
            assert_eq!(selected.schema(), 3);
            assert_eq!(selected.leg(), leg);
            assert_eq!(selected.segment_tick(), Some(1000));
        }
    }

    #[test]
    fn incomplete_segment_leaves_app_unselected() {
        let mut app = App::new();
        for tick in [4, u64::MAX - 56] {
            assert_eq!(
                register_trial(&mut app, Leg::Zero, tick),
                Err("gameplay trial segment cannot cover the fixture")
            );
            assert!(!app.world().contains_resource::<TrialApplication>());
        }
        register_trial(&mut app, Leg::Zero, u64::MAX - 57).unwrap();
    }
}

#[cfg(all(test, feature = "server"))]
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
