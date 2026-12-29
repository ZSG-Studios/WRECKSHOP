//! Typed developer fixture entry. The selected caller owns handoff provenance.
use std::num::NonZeroU64;

#[cfg(feature = "server")]
use bevy::prelude::{PreUpdate, Resource, World};

use crate::shared::trial::timeline::Leg;

const SEGMENT_OFFSET: u64 = 812;
const FINAL_OFFSET: u64 = 57;
#[cfg(feature = "server")]
const MINIMUM_ANCHOR_LEAD: u64 = 300;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum Mode {
    Zero,
    Impaired,
}

impl Mode {
    pub(crate) fn parse(value: &str) -> Result<Self, &'static str> {
        match value {
            "GameplayZero" => Ok(Self::Zero),
            "GameplayImpaired" => Ok(Self::Impaired),
            _ => Err("select one exact supplemental gameplay mode"),
        }
    }

    fn leg(self) -> Leg {
        match self {
            Self::Zero => Leg::Zero,
            Self::Impaired => Leg::Impaired,
        }
    }
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct AnchorSource {
    pub(crate) run: NonZeroU64,
    pub(crate) session: NonZeroU64,
    pub(crate) host_process: NonZeroU64,
    pub(crate) worker_process: NonZeroU64,
    pub(crate) tick: NonZeroU64,
    pub(crate) source_sequence: NonZeroU64,
}

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Proposal {
    pub(crate) mode: Mode,
    pub(crate) source: AnchorSource,
    pub(crate) anchor_tick: u64,
    pub(crate) segment_tick: u64,
    pub(crate) final_tick: u64,
}

impl Proposal {
    fn check_window(self) -> Result<(), &'static str> {
        if self.anchor_tick.checked_add(SEGMENT_OFFSET) != Some(self.segment_tick)
            || self.segment_tick.checked_add(FINAL_OFFSET) != Some(self.final_tick)
        {
            return Err("gameplay segment or final tick differs from the planned window");
        }
        Ok(())
    }
}

#[cfg(feature = "server")]
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) struct Bound(Proposal);

#[cfg(feature = "server")]
impl Bound {
    pub(crate) fn proposal(self) -> Proposal {
        self.0
    }
}

#[cfg(feature = "server")]
#[derive(Resource)]
pub(crate) struct HostStartup {
    mode: Mode,
    bound: Option<Bound>,
}

#[cfg(feature = "server")]
impl HostStartup {
    pub(crate) fn unarmed(mode: Mode) -> Self {
        Self { mode, bound: None }
    }

    pub(crate) fn bind(
        &mut self,
        proposal: Proposal,
        retained_source: AnchorSource,
        minimum_anchor_lead: u64,
        current_tick: u64,
        install: impl FnOnce(Bound) -> Result<(), &'static str>,
    ) -> Result<Bound, &'static str> {
        if self.bound.is_some() {
            return Err("gameplay fixture already bound");
        }
        if proposal.mode != self.mode
            || proposal.source != retained_source
            || retained_source.host_process == retained_source.worker_process
        {
            return Err("gameplay fixture does not match the retained Host anchor");
        }
        let source_tick = retained_source.tick.get();
        let lead = proposal
            .anchor_tick
            .checked_sub(source_tick)
            .ok_or("planned anchor precedes the retained Host tick")?;
        if lead < minimum_anchor_lead.max(MINIMUM_ANCHOR_LEAD)
            || current_tick < source_tick
            || current_tick >= proposal.anchor_tick
        {
            return Err("gameplay selection is outside the ordinary anchor lead");
        }
        proposal.check_window()?;
        let bound = Bound(proposal);
        install(bound)?;
        self.bound = Some(bound);
        Ok(bound)
    }
}

/// Inputs supplied by the approved owner after the RP40 plan and exact SV48 row agree.
#[cfg(feature = "server")]
pub(crate) struct ReviewedSelection {
    pub(crate) proposal: Proposal,
    pub(crate) retained_source: AnchorSource,
    pub(crate) minimum_anchor_lead: u64,
}

#[cfg(feature = "server")]
pub(crate) fn run_host(
    config: super::ServerConfig,
    mode: Mode,
    next_selection: impl FnMut() -> Result<Option<ReviewedSelection>, &'static str>
    + Send
    + Sync
    + 'static,
    publish_selection: impl FnOnce(Result<Bound, &'static str>) + Send + Sync + 'static,
) -> Result<(), String> {
    crate::server::run_with_app(config, || {
        let mut app = crate::server::gameplay_app(mode.leg())?;
        app.insert_resource(HostStartup::unarmed(mode));
        app.add_systems(
            PreUpdate,
            host_selection_update(next_selection, publish_selection),
        );
        Ok(app)
    })
}

/// The callbacks only poll and publish already delivered values. The owner
/// performs any exchange and independent checks outside this update.
#[cfg(feature = "server")]
fn host_selection_update(
    mut next: impl FnMut() -> Result<Option<ReviewedSelection>, &'static str>,
    publish: impl FnOnce(Result<Bound, &'static str>),
) -> impl FnMut(&mut World) {
    let mut publish = Some(publish);
    move |world| {
        if publish.is_none() {
            return;
        }
        let result = match next() {
            Ok(None) => return,
            Err(error) => Err(error),
            Ok(Some(selection)) => bind_host(
                world,
                selection.proposal,
                selection.retained_source,
                selection.minimum_anchor_lead,
            ),
        };
        if let Some(publish) = publish.take() {
            publish(result);
        }
    }
}

/// Bind at the selected Host application's ordinary world update boundary.
/// The caller provides the independently retained native row and checked plan.
#[cfg(feature = "server")]
pub(crate) fn bind_host(
    world: &mut World,
    proposal: Proposal,
    retained_source: AnchorSource,
    minimum_anchor_lead: u64,
) -> Result<Bound, &'static str> {
    if !world.contains_resource::<HostStartup>() {
        return Err("Host was not started with an explicit gameplay selection");
    }
    let tick = world
        .get_resource::<crate::server::simulation::Tick>()
        .ok_or("Host has no committed simulation clock")?
        .committed();
    world.resource_scope(|world, mut startup: bevy::prelude::Mut<HostStartup>| {
        startup.bind(
            proposal,
            retained_source,
            minimum_anchor_lead,
            tick,
            |choice| crate::shared::networking::bind_gameplay_host(world, choice),
        )
    })
}

#[cfg(feature = "client")]
#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub(crate) enum ClientRole {
    A,
    B,
}

#[cfg(feature = "client")]
fn check_client(
    role: ClientRole,
    script_supplied: bool,
    planned: Proposal,
    host_accepted: Proposal,
) -> Result<(), &'static str> {
    if planned != host_accepted {
        return Err("client plan differs from the Host acceptance");
    }
    planned.check_window()?;
    if script_supplied != (role == ClientRole::A) {
        return Err("the selected A requires the reviewed script and B must be passive");
    }
    Ok(())
}

/// The caller reads only the same-run Host result verified by the existing
/// owner, after matching its public identity, proposal, role and staged inputs.
#[cfg(feature = "client")]
pub(crate) fn run_selected_client(
    config: super::ClientConfig,
    role: ClientRole,
    planned: Proposal,
    read_reviewed_acceptance: impl FnOnce() -> Result<Option<Proposal>, String>,
) -> Result<(), String> {
    let accepted = require_host_acceptance(read_reviewed_acceptance)?;
    run_client(config, role, planned, accepted)
}

#[cfg(feature = "client")]
fn require_host_acceptance(
    read: impl FnOnce() -> Result<Option<Proposal>, String>,
) -> Result<Proposal, String> {
    read()?.ok_or_else(|| "selected Host acceptance is unavailable".into())
}

#[cfg(feature = "client")]
fn run_client(
    config: super::ClientConfig,
    role: ClientRole,
    planned: Proposal,
    host_accepted: Proposal,
) -> Result<(), String> {
    check_client(role, config.script.is_some(), planned, host_accepted)?;
    crate::runtime::selection::resolve("blank")?;
    crate::client::run_with_app(config, |supervised, script| {
        if !supervised {
            return Err("selected gameplay client requires the existing supervised route".into());
        }
        crate::client::graphical_trial_app::<crate::shared::trial::GameplayInput>(
            script,
            planned.mode.leg(),
            planned.segment_tick,
        )
        .map_err(str::to_owned)
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn proposal(mode: Mode) -> Proposal {
        let one = NonZeroU64::MIN;
        Proposal {
            mode,
            source: AnchorSource {
                run: one,
                session: one,
                host_process: one,
                worker_process: NonZeroU64::new(2).unwrap(),
                tick: NonZeroU64::new(100).unwrap(),
                source_sequence: NonZeroU64::new(44).unwrap(),
            },
            anchor_tick: 400,
            segment_tick: 1212,
            final_tick: 1269,
        }
    }

    #[test]
    fn exact_modes_and_window() {
        assert_eq!(Mode::parse("GameplayZero"), Ok(Mode::Zero));
        assert_eq!(Mode::parse("GameplayImpaired"), Ok(Mode::Impaired));
        assert!(Mode::parse("gameplayzero").is_err());
        let mut plan = proposal(Mode::Zero);
        assert!(plan.check_window().is_ok());
        plan.final_tick -= 1;
        assert!(plan.check_window().is_err());
    }

    #[cfg(feature = "server")]
    #[test]
    fn host_binds_exactly_once_after_native_match() {
        for mode in [Mode::Zero, Mode::Impaired] {
            let plan = proposal(mode);
            let mut host = HostStartup::unarmed(mode);
            let mut foreign = plan.source;
            foreign.source_sequence = NonZeroU64::new(45).unwrap();
            assert!(host.bind(plan, foreign, 300, 101, |_| panic!()).is_err());
            assert!(
                host.bind(plan, plan.source, 300, 400, |_| panic!())
                    .is_err()
            );
            assert!(
                host.bind(plan, plan.source, 300, 101, |_| Err("refused"))
                    .is_err()
            );
            assert!(host.bound.is_none());
            let bound = host.bind(plan, plan.source, 300, 101, |_| Ok(())).unwrap();
            assert_eq!(bound.proposal(), plan);
            assert!(
                host.bind(plan, plan.source, 300, 101, |_| panic!())
                    .is_err()
            );
        }
    }

    #[cfg(feature = "server")]
    #[test]
    fn selected_update_waits_and_reports_only_the_actual_bind() {
        use std::cell::RefCell;

        let plan = proposal(Mode::Zero);
        let reported = RefCell::new(Vec::new());
        let attempts = std::cell::Cell::new(0);
        let mut update = host_selection_update(
            || {
                attempts.set(attempts.get() + 1);
                if attempts.get() == 1 {
                    return Ok(None);
                }
                Ok(Some(ReviewedSelection {
                    proposal: plan,
                    retained_source: plan.source,
                    minimum_anchor_lead: 300,
                }))
            },
            |result| reported.borrow_mut().push(result),
        );
        let mut world = World::new();
        update(&mut world);
        assert!(reported.borrow().is_empty());
        update(&mut world);
        assert_eq!(
            reported.borrow().as_slice(),
            &[Err(
                "Host was not started with an explicit gameplay selection"
            )]
        );
        update(&mut world);
        assert_eq!(attempts.get(), 2);
    }

    #[cfg(feature = "client")]
    #[test]
    fn selected_client_requires_an_acceptance_from_its_owner() {
        assert!(require_host_acceptance(|| Ok(None)).is_err());
        assert!(require_host_acceptance(|| Err("wrong capture".into())).is_err());
        let accepted = proposal(Mode::Impaired);
        assert_eq!(require_host_acceptance(|| Ok(Some(accepted))), Ok(accepted));
    }

    #[cfg(feature = "client")]
    #[test]
    fn client_requires_matching_host_and_role_script() {
        let plan = proposal(Mode::Impaired);
        assert!(check_client(ClientRole::A, true, plan, plan).is_ok());
        assert!(check_client(ClientRole::B, false, plan, plan).is_ok());
        assert!(check_client(ClientRole::A, false, plan, plan).is_err());
        assert!(check_client(ClientRole::B, true, plan, plan).is_err());
        assert!(check_client(ClientRole::A, true, plan, proposal(Mode::Zero)).is_err());
    }
}

pub(crate) fn project_version(
    project: &crate::runtime::selection::Project,
    app: &bevy::app::App,
    ordinary: crate::shared::networking::ProjectVersion,
) -> Result<crate::shared::networking::ProjectVersion, String> {
    match app
        .world()
        .get_resource::<crate::shared::trial::TrialApplication>()
    {
        Some(selected) => {
            crate::shared::networking::ProjectVersion::from_gameplay(project, selected)
        }
        None => Ok(ordinary),
    }
}
