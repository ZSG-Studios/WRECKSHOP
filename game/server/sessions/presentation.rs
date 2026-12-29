//! Optional ordinary D-29 viewer presentation for the authored session.
use std::num::NonZeroU64;

use bevy::prelude::*;

use crate::server::{
    authority::presentation::{ViewMode, ViewerPresentation},
    live::AuthorityFact,
    simulation::{Phase, Tick},
};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(in crate::server) enum DisplayStep {
    HidePosition,
    HideContact,
    Restore,
}

impl DisplayStep {
    fn before_offset(self) -> u64 {
        match self {
            Self::HidePosition => 1280,
            Self::HideContact => 1360,
            Self::Restore => 1440,
        }
    }

    fn next(self) -> Option<Self> {
        match self {
            Self::HidePosition => Some(Self::HideContact),
            Self::HideContact => Some(Self::Restore),
            Self::Restore => None,
        }
    }

    pub(in crate::server) fn wire_name(self) -> &'static str {
        match self {
            Self::HidePosition => "hidePosition",
            Self::HideContact => "hideContact",
            Self::Restore => "restore",
        }
    }

    fn mode(self) -> ViewMode {
        match self {
            Self::HidePosition => ViewMode::PositionHidden,
            Self::HideContact => ViewMode::ContactHidden,
            Self::Restore => ViewMode::Visible,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(in crate::server) struct DisplayTransition {
    pub step: DisplayStep,
    pub tick: u64,
}

#[derive(Clone, Copy, Default, Debug, PartialEq, Eq)]
pub(in crate::server) enum DisplayObservation {
    #[default]
    NoTransition,
    Applied(DisplayTransition),
    Missed(DisplayTransition),
}

struct Binding {
    viewer_b: NonZeroU64,
    anchor: NonZeroU64,
    next: Option<DisplayStep>,
    pending: Option<DisplayTransition>,
    observed: DisplayObservation,
}

impl Binding {
    fn new(viewer_b: NonZeroU64, anchor: NonZeroU64) -> Option<Self> {
        anchor
            .get()
            .checked_add(DisplayStep::Restore.before_offset())?;
        Some(Self {
            viewer_b,
            anchor,
            next: Some(DisplayStep::HidePosition),
            pending: None,
            observed: DisplayObservation::NoTransition,
        })
    }

    fn stage(&mut self, transition: DisplayTransition, committed: u64) -> Result<(), &'static str> {
        if self.next != Some(transition.step) || self.pending.is_some() {
            return Err("display transition is out of order or already staged");
        }
        let fence = self.anchor.get() + transition.step.before_offset();
        if transition.tick <= committed
            || transition.tick <= self.anchor.get()
            || transition.tick >= fence
        {
            return Err("display transition is outside its authored tick window");
        }
        self.pending = Some(transition);
        Ok(())
    }

    fn take_due(&mut self, tick: u64) -> Option<DisplayTransition> {
        let pending = self.pending?;
        if tick < pending.tick {
            return None;
        }
        self.pending = None;
        if tick > pending.tick {
            self.miss(pending);
            return None;
        }
        Some(pending)
    }

    fn miss(&mut self, transition: DisplayTransition) {
        self.next = None;
        self.observed = DisplayObservation::Missed(transition);
    }

    fn applied(&mut self, transition: DisplayTransition) {
        self.next = transition.step.next();
        self.observed = DisplayObservation::Applied(transition);
    }
}

#[derive(Resource)]
struct SelectedDisplay(Binding);

/// Bind verified Full metadata once, outside the running FixedUpdate schedule.
/// The unselected app never installs the display system.
pub(in crate::server) fn bind(
    world: &mut World,
    viewer_b: NonZeroU64,
    anchor: NonZeroU64,
) -> Result<(), &'static str> {
    let binding =
        Binding::new(viewer_b, anchor).ok_or("display anchor overflows its authored window")?;
    if world.contains_resource::<SelectedDisplay>()
        || world.contains_resource::<ViewerPresentation>()
    {
        return Err("viewer presentation is already bound");
    }
    if !world.contains_resource::<Tick>() || !world.contains_resource::<Messages<AuthorityFact>>() {
        return Err("display requires the live authority clock and recorder");
    }
    world
        .try_schedule_scope(FixedUpdate, |_, schedule| {
            schedule.add_systems(apply_display.after(Phase::Finish).before(Phase::Publish));
        })
        .map_err(|_| "display must bind between fixed updates")?;
    world.insert_resource(SelectedDisplay(binding));
    world.insert_resource(ViewerPresentation::new(viewer_b.get(), ViewMode::Visible));
    Ok(())
}

/// Stage the actual accepted ordinary display action. This is not its application receipt.
pub(in crate::server) fn stage(
    world: &mut World,
    transition: DisplayTransition,
) -> Result<(), &'static str> {
    let committed = world
        .get_resource::<Tick>()
        .ok_or("display authority clock is unavailable")?
        .committed();
    if !world.contains_resource::<ViewerPresentation>() {
        return Err("display viewer is not bound");
    }
    world
        .get_resource_mut::<SelectedDisplay>()
        .ok_or("selected display is not bound")?
        .0
        .stage(transition, committed)
}

pub(in crate::server) fn observed(world: &World) -> Option<DisplayObservation> {
    Some(world.get_resource::<SelectedDisplay>()?.0.observed)
}

/// Verified public plan and actual admission are supplied by the same-run owner.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(crate) struct FullDisplaySettings {
    pub run: String,
    pub session: String,
    pub host: NonZeroU64,
    pub viewer_b: NonZeroU64,
    pub anchor: NonZeroU64,
    pub fences: [u64; 3],
    pub trigger_ticks: [u64; 3],
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum FullDisplaySource {
    Admission {
        sequence: u64,
        tick: u64,
        peer: u64,
        epoch: u64,
        player: u64,
    },
    Commit {
        sequence: u64,
        tick: u64,
    },
}

pub(crate) struct FullDisplayRequest {
    pub expected: FullDisplaySettings,
    pub source_sha256: [u8; 32],
    pub scenario_sha256: [u8; 32],
    pub admission: FullDisplaySource,
    pub anchor_source: FullDisplaySource,
}

pub(in crate::server) struct FullDisplayAdmission {
    pub run: String,
    pub session: String,
    pub host: NonZeroU64,
    pub player: NonZeroU64,
    pub tick: NonZeroU64,
    pub sequence: NonZeroU64,
}

#[derive(Resource)]
struct FullDisplay {
    settings: FullDisplaySettings,
    admission: FullDisplayAdmission,
    next: usize,
    prior: Option<DisplayTransition>,
    failed: bool,
}

const FULL_STEPS: [DisplayStep; 3] = [
    DisplayStep::HidePosition,
    DisplayStep::HideContact,
    DisplayStep::Restore,
];
const PRIOR_CHECKPOINTS: [u64; 3] = [1214, 1294, 1376];
const WAKE_OFFSETS: [u64; 3] = [1240, 1320, 1400];

/// Construct the candidate from original same-Host observations and the frozen Full plan.
pub(in crate::server) fn decide_full_display(
    identity: crate::shared::diagnostics::CaptureIdentity,
    committed: u64,
    request: &FullDisplayRequest,
    sources: &std::collections::VecDeque<FullDisplaySource>,
) -> Result<(FullDisplaySettings, FullDisplayAdmission), &'static str> {
    use crate::shared::diagnostics::Role;

    if request.source_sha256 == [0; 32]
        || !matches!(identity.role, Role::Authority)
        || identity.run_id == 0
        || identity.session_id == 0
    {
        return Err("missing Full request source or Host identity");
    }
    let (
        FullDisplaySource::Admission {
            sequence,
            tick,
            peer,
            epoch,
            player,
        },
        FullDisplaySource::Commit {
            sequence: source_sequence,
            tick: source_tick,
        },
    ) = (request.admission, request.anchor_source)
    else {
        return Err("incorrect Full source types");
    };
    if [
        sequence,
        tick,
        peer,
        epoch,
        player,
        source_sequence,
        source_tick,
    ]
    .contains(&0)
        || source_sequence >= sequence
        || source_tick >= tick
        || tick > committed
        || !sources.contains(&request.admission)
        || !sources.contains(&request.anchor_source)
    {
        return Err("Full source records do not match this Host");
    }
    let host = NonZeroU64::new(identity.process).ok_or("missing Host process")?;
    let viewer_b = NonZeroU64::new(player).ok_or("missing admitted B")?;
    let anchor = source_tick
        .checked_add(2700)
        .and_then(NonZeroU64::new)
        .ok_or("Full base overflow")?;
    let fence = anchor
        .get()
        .checked_add(1440)
        .ok_or("Full fence overflow")?;
    if tick >= anchor.get() + PRIOR_CHECKPOINTS[0] || committed >= anchor.get() + WAKE_OFFSETS[0] {
        return Err("Full B admission or application is too late");
    }
    let settings = FullDisplaySettings {
        run: identity.run_id.to_string(),
        session: identity.session_id.to_string(),
        host,
        viewer_b,
        anchor,
        fences: [anchor.get() + 1280, anchor.get() + 1360, fence],
        trigger_ticks: WAKE_OFFSETS.map(|wake| anchor.get() + wake),
    };
    if settings != request.expected {
        return Err("requested Full settings differ from Host decision");
    }
    let admission = FullDisplayAdmission {
        run: identity.run_id.to_string(),
        session: identity.session_id.to_string(),
        host,
        player: viewer_b,
        tick: NonZeroU64::new(tick).ok_or("missing B admission tick")?,
        sequence: NonZeroU64::new(sequence).ok_or("missing B admission sequence")?,
    };
    Ok((settings, admission))
}

pub(in crate::server) fn accepted_full_display(world: &World) -> Option<FullDisplaySettings> {
    Some(world.get_resource::<FullDisplay>()?.settings.clone())
}

impl FullDisplaySettings {
    /// Called outside FixedUpdate after the explicit Full plan and B admission are verified.
    pub(in crate::server) fn bind(
        world: &mut World,
        expected: &Self,
        accepted: Self,
        admission: FullDisplayAdmission,
    ) -> Result<(), &'static str> {
        if expected != &accepted
            || accepted.run.is_empty()
            || accepted.session.is_empty()
            || accepted.run != admission.run
            || accepted.session != admission.session
            || accepted.host != admission.host
            || accepted.viewer_b != admission.player
        {
            return Err("Full display settings or B admission differ");
        }
        let committed = world
            .get_resource::<Tick>()
            .ok_or("Full display clock unavailable")?
            .committed();
        if admission.tick.get() > committed
            || accepted
                .anchor
                .get()
                .checked_add(PRIOR_CHECKPOINTS[0])
                .is_none_or(|cutoff| admission.tick.get() >= cutoff)
            || committed >= accepted.trigger_ticks[0]
        {
            return Err("Full display admission or first trigger is outside the current window");
        }
        for (index, step) in FULL_STEPS.into_iter().enumerate() {
            let anchor = accepted.anchor.get();
            let trigger = accepted.trigger_ticks[index];
            if anchor.checked_add(step.before_offset()) != Some(accepted.fences[index])
                || anchor.checked_add(WAKE_OFFSETS[index]) != Some(trigger)
                || anchor
                    .checked_add(PRIOR_CHECKPOINTS[index])
                    .is_none_or(|prior| trigger < prior)
                || trigger
                    .checked_add(1)
                    .is_none_or(|target| target >= accepted.fences[index])
            {
                return Err("Full display trigger or fence differs from the authored window");
            }
        }
        world
            .try_schedule_scope(FixedPostUpdate, |world, schedule| {
                bind(world, accepted.viewer_b, accepted.anchor)?;
                crate::server::live::add_full_display_scheduler(schedule);
                Ok::<(), &'static str>(())
            })
            .map_err(|_| "Full display must bind outside FixedPostUpdate")??;
        world.insert_resource(FullDisplay {
            settings: accepted,
            admission,
            next: 0,
            prior: None,
            failed: false,
        });
        Ok(())
    }
}

pub(in crate::server) struct FullDisplayDecision {
    pub player: u64,
    pub admission_sequence: u64,
    pub anchor: u64,
    pub committed: u64,
    pub transition: DisplayTransition,
}

fn plan_transition(
    step: DisplayStep,
    trigger: u64,
    fence: u64,
    committed: u64,
    prior: Option<DisplayTransition>,
    observed: DisplayObservation,
) -> Result<Option<DisplayTransition>, &'static str> {
    if committed < trigger {
        return Ok(None);
    }
    if committed != trigger {
        return Err("authored Full display trigger was missed");
    }
    if observed
        != prior.map_or(
            DisplayObservation::NoTransition,
            DisplayObservation::Applied,
        )
        || prior.is_some_and(|prior| prior.tick >= committed)
    {
        return Err("previous Full display application not observed");
    }
    let tick = committed
        .checked_add(1)
        .filter(|tick| *tick < fence)
        .ok_or("Full display target is outside the exclusive fence")?;
    Ok(Some(DisplayTransition { step, tick }))
}

/// Own the ordinary display decision after the actual Host commit and lane capture.
pub(in crate::server) fn advance_full_display(
    world: &mut World,
) -> Result<Option<FullDisplayDecision>, &'static str> {
    let Some(full) = world.get_resource::<FullDisplay>() else {
        return Ok(None);
    };
    if full.failed || full.next == FULL_STEPS.len() {
        return Ok(None);
    }
    let index = full.next;
    let committed = world
        .get_resource::<Tick>()
        .ok_or("Full display clock unavailable")?
        .committed();
    let trigger = full.settings.trigger_ticks[index];
    let result = if committed == trigger
        && !world
            .get_resource::<crate::server::simulation::Trace>()
            .is_some_and(|trace| {
                let records = trace.records();
                let prior = full.settings.anchor.get() + PRIOR_CHECKPOINTS[index];
                records
                    .back()
                    .is_some_and(|record| record.tick == committed)
                    && records.iter().rev().any(|record| record.tick == prior)
            }) {
        Err("Full display trigger or prior checkpoint has no committed lane record")
    } else {
        observed(world)
            .ok_or("Full display observation unavailable")
            .and_then(|actual| {
                plan_transition(
                    FULL_STEPS[index],
                    trigger,
                    full.settings.fences[index],
                    committed,
                    full.prior,
                    actual,
                )
            })
    };
    let admission_sequence = full.admission.sequence.get();
    let anchor = full.settings.anchor.get();
    let player = full.settings.viewer_b.get();
    let result = result.and_then(|transition| {
        if let Some(transition) = transition {
            stage(world, transition)?;
        }
        Ok(transition)
    });
    let mut full = world.resource_mut::<FullDisplay>();
    match result {
        Ok(Some(transition)) => {
            full.next += 1;
            full.prior = Some(transition);
            Ok(Some(FullDisplayDecision {
                player,
                admission_sequence,
                anchor,
                committed,
                transition,
            }))
        }
        Ok(None) => Ok(None),
        Err(error) => {
            full.failed = true;
            Err(error)
        }
    }
}

fn apply_display(
    tick: Res<Tick>,
    mut selected: ResMut<SelectedDisplay>,
    viewer: Option<ResMut<ViewerPresentation>>,
    mut facts: MessageWriter<AuthorityFact>,
) {
    let binding = &mut selected.0;
    let current = tick.current();
    let Some(pending) = binding.pending.filter(|pending| pending.tick <= current) else {
        return;
    };
    if let Some(transition) = binding.take_due(current) {
        if let Some(mut viewer) = viewer.filter(|viewer| viewer.player() == binding.viewer_b.get())
        {
            viewer.set_mode(transition.step.mode());
            binding.applied(transition);
        } else {
            binding.miss(transition);
        }
    }
    facts.write(AuthorityFact::ViewerDisplay {
        player: binding.viewer_b.get(),
        anchor_tick: binding.anchor.get(),
        step: pending.step.wire_name(),
        target_tick: pending.tick,
        tick: current,
        applied: binding.observed == DisplayObservation::Applied(pending),
    });
}

#[cfg(test)]
mod tests {
    use super::*;

    fn selected() -> Binding {
        Binding::new(NonZeroU64::new(52).unwrap(), NonZeroU64::new(100).unwrap()).unwrap()
    }

    #[test]
    fn full_display_acceptance_requires_original_native_sources_and_current_window() {
        use crate::shared::diagnostics::{CaptureIdentity, Role};

        let id = |value| NonZeroU64::new(value).unwrap();
        let identity = CaptureIdentity {
            run_id: 11,
            session_id: 12,
            process: 13,
            role: Role::Authority,
        };
        let admission = FullDisplaySource::Admission {
            sequence: 3005,
            tick: 3800,
            peer: 29,
            epoch: 1,
            player: 52,
        };
        let anchor_source = FullDisplaySource::Commit {
            sequence: 9,
            tick: 100,
        };
        let mut request = FullDisplayRequest {
            expected: FullDisplaySettings {
                run: "11".into(),
                session: "12".into(),
                host: id(13),
                viewer_b: id(52),
                anchor: id(2800),
                fences: [4080, 4160, 4240],
                trigger_ticks: [4040, 4120, 4200],
            },
            source_sha256: [5; 32],
            scenario_sha256: [6; 32],
            admission,
            anchor_source,
        };
        let sources = std::collections::VecDeque::from([anchor_source, admission]);
        let (accepted, observed) = decide_full_display(identity, 4000, &request, &sources).unwrap();
        assert_eq!(accepted.anchor.get(), 2800);
        assert_eq!(observed.sequence.get(), 3005);
        assert!(decide_full_display(identity, 4040, &request, &sources).is_err());
        assert!(
            decide_full_display(
                identity,
                4000,
                &request,
                &std::collections::VecDeque::from([admission])
            )
            .is_err()
        );
        assert!(
            decide_full_display(
                CaptureIdentity {
                    process: 14,
                    ..identity
                },
                4000,
                &request,
                &sources
            )
            .is_err()
        );
        request.expected.viewer_b = id(53);
        assert!(decide_full_display(identity, 4000, &request, &sources).is_err());
    }

    #[test]
    fn full_display_schedules_only_at_the_authored_trigger_with_actual_prior_application() {
        let first = DisplayTransition {
            step: DisplayStep::HidePosition,
            tick: 1251,
        };
        assert_eq!(
            plan_transition(
                DisplayStep::HidePosition,
                1250,
                1280,
                1249,
                None,
                DisplayObservation::NoTransition
            ),
            Ok(None)
        );
        assert_eq!(
            plan_transition(
                DisplayStep::HidePosition,
                1250,
                1280,
                1250,
                None,
                DisplayObservation::NoTransition
            ),
            Ok(Some(first))
        );
        assert!(
            plan_transition(
                DisplayStep::HidePosition,
                1250,
                1280,
                1251,
                None,
                DisplayObservation::NoTransition
            )
            .is_err()
        );
        assert!(
            plan_transition(
                DisplayStep::HidePosition,
                1279,
                1280,
                1279,
                None,
                DisplayObservation::NoTransition
            )
            .is_err()
        );
        assert!(
            plan_transition(
                DisplayStep::HideContact,
                1320,
                1360,
                1320,
                Some(first),
                DisplayObservation::Missed(first)
            )
            .is_err()
        );
        assert_eq!(
            plan_transition(
                DisplayStep::HideContact,
                1320,
                1360,
                1320,
                Some(first),
                DisplayObservation::Applied(first)
            ),
            Ok(Some(DisplayTransition {
                step: DisplayStep::HideContact,
                tick: 1321,
            }))
        );
    }

    #[test]
    fn full_display_refuses_different_run_viewer_and_exclusive_fence() {
        let mut host = scheduled_host();
        update_clock(&mut host, 17);
        let id = |n| NonZeroU64::new(n).unwrap();
        let settings = FullDisplaySettings {
            run: "full".into(),
            session: "session".into(),
            host: id(11),
            viewer_b: id(52),
            anchor: id(1),
            fences: [1281, 1361, 1441],
            trigger_ticks: [1241, 1321, 1401],
        };
        let admission = |run: &str, player| FullDisplayAdmission {
            run: run.into(),
            session: settings.session.clone(),
            host: settings.host,
            player: id(player),
            tick: id(1),
            sequence: id(12),
        };
        let world = host.world_mut();
        assert!(
            FullDisplaySettings::bind(world, &settings, settings.clone(), admission("other", 52))
                .is_err()
        );
        assert!(
            FullDisplaySettings::bind(world, &settings, settings.clone(), admission("full", 7))
                .is_err()
        );
        let mut late = settings.clone();
        late.trigger_ticks[0] = 1280;
        assert!(
            FullDisplaySettings::bind(world, &late, late.clone(), admission("full", 52)).is_err()
        );
        assert!(advance_full_display(world).unwrap().is_none());
        FullDisplaySettings::bind(world, &settings, settings.clone(), admission("full", 52))
            .unwrap();
        assert!(advance_full_display(world).unwrap().is_none());
        assert!(
            FullDisplaySettings::bind(world, &settings, settings.clone(), admission("full", 52))
                .is_err()
        );
    }

    #[test]
    fn full_display_wake_and_application_survive_a_multi_tick_update() {
        for retain_checkpoint in [true, false] {
            check_full_display_catch_up(retain_checkpoint);
        }
    }

    fn check_full_display_catch_up(retain_checkpoint: bool) {
        let mut host = scheduled_host();
        update_clock(&mut host, 17);
        let id = |n| NonZeroU64::new(n).unwrap();
        let settings = FullDisplaySettings {
            run: "full".into(),
            session: "session".into(),
            host: id(11),
            viewer_b: id(52),
            anchor: id(1),
            fences: [1281, 1361, 1441],
            trigger_ticks: [1241, 1321, 1401],
        };
        let admission = || FullDisplayAdmission {
            run: settings.run.clone(),
            session: settings.session.clone(),
            host: settings.host,
            player: settings.viewer_b,
            tick: id(1),
            sequence: id(12),
        };
        FullDisplaySettings::bind(host.world_mut(), &settings, settings.clone(), admission())
            .unwrap();
        for _ in 0..206 {
            update_clock(&mut host, 100);
        }
        for _ in 0..3 {
            update_clock(&mut host, 17);
        }
        assert_eq!(host.world().resource::<Tick>().committed(), 1240);
        update_clock(&mut host, 0);
        assert_eq!(host.world().resource::<Tick>().committed(), 1240);
        assert_eq!(host.world().resource::<FullDisplay>().next, 0);

        if !retain_checkpoint {
            host.insert_resource(crate::server::simulation::Trace::default());
        }
        let mut cursor = host
            .world()
            .resource::<Messages<AuthorityFact>>()
            .get_cursor_current();
        update_clock(&mut host, 34);
        assert_eq!(host.world().resource::<Tick>().committed(), 1242);
        if !retain_checkpoint {
            let full = host.world().resource::<FullDisplay>();
            assert!(full.failed);
            assert_eq!(full.next, 0);
            assert_eq!(
                observed(host.world()),
                Some(DisplayObservation::NoTransition)
            );
            assert_eq!(
                cursor
                    .read(host.world().resource::<Messages<AuthorityFact>>())
                    .count(),
                0
            );
            return;
        }
        let first = DisplayTransition {
            step: DisplayStep::HidePosition,
            tick: 1242,
        };
        assert_eq!(host.world().resource::<FullDisplay>().prior, Some(first));
        assert_eq!(
            observed(host.world()),
            Some(DisplayObservation::Applied(first))
        );
        let actual = cursor
            .read(host.world().resource::<Messages<AuthorityFact>>())
            .filter(|fact| {
                matches!(
                    fact,
                    AuthorityFact::ViewerDisplay {
                        tick: 1242,
                        target_tick: 1242,
                        applied: true,
                        ..
                    }
                )
            })
            .count();
        assert_eq!(actual, 1);
        update_clock(&mut host, 34);
        assert_eq!(host.world().resource::<FullDisplay>().next, 1);
        assert_eq!(
            cursor
                .read(host.world().resource::<Messages<AuthorityFact>>())
                .count(),
            0
        );
    }

    #[test]
    fn authored_display_steps_apply_only_at_the_exact_tick_in_order() {
        let mut binding = selected();
        for (step, tick) in [
            (DisplayStep::HidePosition, 1379),
            (DisplayStep::HideContact, 1459),
            (DisplayStep::Restore, 1539),
        ] {
            let transition = DisplayTransition { step, tick };
            binding.stage(transition, tick - 1).unwrap();
            assert_eq!(binding.take_due(tick - 1), None);
            assert_eq!(binding.take_due(tick), Some(transition));
            binding.applied(transition);
            assert_eq!(binding.observed, DisplayObservation::Applied(transition));
        }
    }

    #[test]
    fn wrong_phase_duplicate_and_exclusive_boundary_are_refused() {
        let mut binding = selected();
        assert!(
            binding
                .stage(
                    DisplayTransition {
                        step: DisplayStep::HideContact,
                        tick: 101
                    },
                    100
                )
                .is_err()
        );
        assert!(
            binding
                .stage(
                    DisplayTransition {
                        step: DisplayStep::HidePosition,
                        tick: 1380
                    },
                    100
                )
                .is_err()
        );
        let first = DisplayTransition {
            step: DisplayStep::HidePosition,
            tick: 1200,
        };
        binding.stage(first, 100).unwrap();
        assert!(binding.stage(first, 100).is_err());
    }

    #[test]
    fn missed_application_is_observed_without_late_application_or_progression() {
        let mut binding = selected();
        let first = DisplayTransition {
            step: DisplayStep::HidePosition,
            tick: 1200,
        };
        binding.stage(first, 1100).unwrap();
        assert_eq!(binding.take_due(1201), None);
        assert_eq!(binding.observed, DisplayObservation::Missed(first));
        assert!(
            binding
                .stage(
                    DisplayTransition {
                        step: DisplayStep::HideContact,
                        tick: 1202
                    },
                    1201
                )
                .is_err()
        );
    }

    #[derive(Resource, Default)]
    struct BeforePublish(Option<(u64, DisplayObservation)>);

    fn witness_publish(
        tick: Res<Tick>,
        selected: Option<Res<SelectedDisplay>>,
        mut witness: ResMut<BeforePublish>,
    ) {
        witness.0 = selected.map(|display| (tick.current(), display.0.observed));
    }

    fn scheduled_host() -> App {
        use crate::{runtime::addon_host::Selection, server::sessions::SessionState};

        let mut host = crate::server::app(Selection {
            experience: "blank".into(),
            mode: None,
            client: Vec::new(),
            server: Vec::new(),
        });
        host.add_message::<AuthorityFact>()
            .init_resource::<BeforePublish>()
            .add_systems(FixedUpdate, witness_publish.in_set(Phase::Publish))
            .insert_resource(bevy::time::TimeUpdateStrategy::ManualDuration(
                std::time::Duration::ZERO,
            ));
        host.finish();
        host.cleanup();
        host.update();
        host.world_mut()
            .resource_mut::<NextState<SessionState>>()
            .set(SessionState::Open);
        update_clock(&mut host, 0);
        host
    }

    fn update_clock(host: &mut App, milliseconds: u64) {
        host.insert_resource(bevy::time::TimeUpdateStrategy::ManualDuration(
            std::time::Duration::from_millis(milliseconds),
        ));
        host.update();
    }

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

    #[test]
    fn ordinary_app_has_no_selected_display_resource() {
        let app = App::new();
        assert!(observed(app.world()).is_none());
        assert!(!app.world().contains_resource::<ViewerPresentation>());
    }
}
