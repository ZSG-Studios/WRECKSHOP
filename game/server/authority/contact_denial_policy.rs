//! One explicitly selected ordinary local session's original contact policy.
//! Native physics occurrences select transitions; no role, anchor or wall clock does.
#![cfg(all(windows, debug_assertions))]

use super::{Authority, Refusal, SessionPolicy, contact_denial_slots::SlotObservationSelection};
use crate::server::live::LaneSample;
use bevy::prelude::{Resource, World};

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) struct ContactDenialScope {
    pub(crate) run: u64,
    pub(crate) session: u64,
    pub(crate) host: u64,
}
impl ContactDenialScope {
    fn valid(self) -> bool {
        [self.run, self.session, self.host]
            .into_iter()
            .all(|value| value > 0 && value <= i64::MAX as u64)
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum PhysicalPhase {
    BeforeFirstBegin,
    FirstDenied { begin: u64 },
    FirstExit { begin: u64, exit: u64 },
    Restored { begin: u64, exit: u64, second_begin: Option<u64> },
}

#[derive(Resource)]
pub(crate) struct ContactDenialPolicy {
    scope: ContactDenialScope,
    original: SessionPolicy,
    withheld: SessionPolicy,
    requested: u32,
    phase: PhysicalPhase,
    last_sample: Option<u64>,
}

/// Called only by the original fixed13 Host selection, before registration.
/// Uses the existing native policy operation and the original resolved ceiling.
pub(crate) fn arm(
    world: &mut World,
    scope: ContactDenialScope,
    selection: SlotObservationSelection,
) -> Result<(), Refusal> {
    if !scope.valid() || world.contains_resource::<ContactDenialPolicy>() {
        return Err(Refusal::Denied);
    }
    let original = world.get_resource::<SessionPolicy>().copied().ok_or(Refusal::Denied)?;
    let authority = world.get_resource::<Authority>().ok_or(Refusal::Denied)?;
    let requested = authority.requested;
    if !authority.contact_denial_policy_can_arm()
        || original.0 & requested & 4 == 0
        || authority.policy != SessionPolicy(original.0 & requested)
        || authority.next_policy != authority.policy
        || authority.policy_revision.checked_add(1).is_none()
    {
        return Err(Refusal::Denied);
    }
    // Keep movement/read_x exactly as selected. Withholding one contact bit
    // never enlarges the original resource or resolved requested grants.
    let withheld = SessionPolicy(original.0 & !4);
    super::update_policy(world, withheld)?;
    if !world
        .get_resource_mut::<Authority>()
        .ok_or(Refusal::Denied)?
        .select_slot_observation(selection)
    {
        return Err(Refusal::Denied);
    }
    world.insert_resource(ContactDenialPolicy {
        scope, original, withheld, requested,
        phase: PhysicalPhase::BeforeFirstBegin,
        last_sample: None,
    });
    Ok(())
}

impl ContactDenialPolicy {
    pub(crate) fn scope(&self) -> ContactDenialScope { self.scope }
    pub(crate) fn denied_begin_tick(&self) -> Option<u64> {
        match self.phase {
            PhysicalPhase::BeforeFirstBegin => None,
            PhysicalPhase::FirstDenied { begin }
            | PhysicalPhase::FirstExit { begin, .. }
            | PhysicalPhase::Restored { begin, .. } => Some(begin),
        }
    }
    pub(crate) fn restored_after_exit_tick(&self) -> Option<u64> {
        match self.phase {
            PhysicalPhase::Restored { exit, .. } => Some(exit),
            _ => None,
        }
    }
    pub(crate) fn second_begin_tick(&self) -> Option<u64> {
        match self.phase {
            PhysicalPhase::Restored { second_begin, .. } => second_begin,
            _ => None,
        }
    }

    /// Observe the actual completed physical sample at Publish, before the
    /// existing contact queue/cue gate. This changes no policy at Publish.
    pub(crate) fn on_sample(
        &mut self,
        sample: LaneSample,
        effective: SessionPolicy,
    ) -> Result<(), Refusal> {
        if sample.tick == 0
            || self.last_sample.is_some_and(|previous| previous.checked_add(1) != Some(sample.tick))
            || (sample.began && sample.ended)
        {
            return Err(Refusal::Window);
        }
        let next = match self.phase {
            PhysicalPhase::BeforeFirstBegin => {
                if sample.ended || (sample.overlapping && !sample.began) {
                    return Err(Refusal::Window);
                }
                if sample.began {
                    if !sample.overlapping || effective.0 & 4 != 0 {
                        return Err(Refusal::Denied);
                    }
                    PhysicalPhase::FirstDenied { begin: sample.tick }
                } else { self.phase }
            }
            PhysicalPhase::FirstDenied { begin } => {
                if effective.0 & 4 != 0 || sample.began {
                    return Err(Refusal::Denied);
                }
                if sample.ended {
                    if sample.overlapping || sample.tick <= begin {
                        return Err(Refusal::Window);
                    }
                    PhysicalPhase::FirstExit { begin, exit: sample.tick }
                } else {
                    if !sample.overlapping { return Err(Refusal::Window); }
                    self.phase
                }
            }
            // Collect must stage restoration before the next physical sample.
            PhysicalPhase::FirstExit { .. } => return Err(Refusal::Window),
            PhysicalPhase::Restored { begin, exit, second_begin } => {
                if sample.began && second_begin.is_none() {
                    if !sample.overlapping || effective.0 & 4 == 0 || sample.tick <= exit {
                        return Err(Refusal::Denied);
                    }
                    PhysicalPhase::Restored { begin, exit, second_begin: Some(sample.tick) }
                } else { self.phase }
            }
        };
        self.phase = next;
        self.last_sample = Some(sample.tick);
        Ok(())
    }

    /// At the original Collect boundary, before normal policy reconciliation
    /// and authority.collect. Additions still take effect through that Collect.
    pub(crate) fn before_collect(
        &mut self,
        authority: &mut Authority,
        resource: &mut SessionPolicy,
        tick: u64,
    ) -> Result<(), Refusal> {
        if matches!(self.phase, PhysicalPhase::Restored { .. }) { return Ok(()); }
        // Never overwrite an unrelated policy change or a changed ceiling.
        if *resource != self.withheld || authority.requested != self.requested
            || authority.next_policy != SessionPolicy(self.withheld.0 & self.requested)
            || authority.policy.0 & 4 != 0
        {
            return Err(Refusal::Denied);
        }
        if let PhysicalPhase::FirstExit { begin, exit } = self.phase {
            if exit.checked_add(1) != Some(tick) || self.last_sample != Some(exit) {
                return Err(Refusal::Window);
            }
            // Exactly the original update_policy contract, within the existing
            // system's disjoint ResMut borrows; set_policy keeps its revision,
            // requested-grant intersection and pending-decision invalidation.
            authority.set_policy(self.original)?;
            *resource = self.original;
            self.phase = PhysicalPhase::Restored { begin, exit, second_begin: None };
        }
        Ok(())
    }
}
