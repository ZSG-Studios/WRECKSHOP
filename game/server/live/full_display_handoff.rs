//! Ignored DB99 proposal: one ordinary Full request, no IO, waits or acceptance synthesis.
//! Intended location: game/server/live/full_display_handoff.rs (Windows debug Host only).
use super::{
    FullDisplayRequest, FullDisplaySettings, FullDisplayVerdict, apply_full_display_request,
};
use bevy::prelude::World;

pub(crate) const REQUEST_LEAF: &str = "full-display-request.json";
pub(crate) const RESULT_LEAF: &str = "full-display-result.json";
pub(crate) const MAX_BYTES: usize = 4096;

/// Supplied by the actual native Host startup/capture owner, never decoded from the request.
pub(crate) struct NativeHostScope {
    pub run: String,
    pub session: String,
    pub host: u64,
}

/// Produced only by the fixed bounded fixture decoder from one immutable file's
/// actual bytes. The digest is computed by that decoder, not present inside JSON.
/// Decoder/real IO installation is a separate reviewed prerequisite.
pub(crate) struct ReadyDisplayRequest {
    pub request: FullDisplayRequest,
    pub byte_length: usize,
    pub actual_bytes_sha256: [u8; 32],
    pub frozen_anchor_lead_ticks: u64,
    pub scenario_sha256: [u8; 32],
    pub independently_reviewed_scenario_sha256: [u8; 32],
}

/// Created once after native Sink installation and before any source observation.
pub(crate) struct FullDisplayHandoff {
    consumed: bool,
    scenario_sha256: [u8; 32],
}

/// Returned Result is native callback completion only. It is NOT an adoption
/// receipt. Only SV62's distinct native source-bound fact supplies that verdict.
pub(crate) fn deliver_to_host(
    world: &mut World,
    handoff: &mut FullDisplayHandoff,
    actual: &NativeHostScope,
    ready: ReadyDisplayRequest,
) -> Result<FullDisplayVerdict, &'static str> {
    if handoff.consumed {
        return Err("Full display fixture already consumed");
    }
    handoff.consumed = true;
    if !(1..=MAX_BYTES).contains(&ready.byte_length)
        || ready.scenario_sha256 == [0; 32]
        || ready.scenario_sha256 != ready.independently_reviewed_scenario_sha256
        || ready.frozen_anchor_lead_ticks != 2700
        || ready.request.scenario_sha256 != handoff.scenario_sha256
        || ready.request.scenario_sha256 != ready.scenario_sha256
        || ready.request.source_sha256 == [0; 32]
        || ready.request.source_sha256 != ready.actual_bytes_sha256
        || actual.run.is_empty()
        || actual.session.is_empty()
        || actual.host == 0
        || ready.request.expected.run != actual.run
        || ready.request.expected.session != actual.session
        || ready.request.expected.host.get() != actual.host
    {
        return Err("Full display fixture source or actual Host scope differs");
    }
    // SV62 checks actual retained original admission/commit sources and its
    // original timing, constructs/retains native adopted config, binds SV58 and
    // emits its genuine verdict. Nothing in this adapter creates accepted settings.
    apply_full_display_request(world, ready.request)
}

pub(crate) fn prepare_for_host(
    world: &mut World,
    scenario_sha256: [u8; 32],
) -> Result<FullDisplayHandoff, &'static str> {
    if scenario_sha256 == [0; 32] {
        return Err("Original scenario pin missing");
    }
    super::arm_full_display_sources(world, scenario_sha256)?;
    Ok(FullDisplayHandoff {
        consumed: false,
        scenario_sha256,
    })
}

/// Borrow the actual native outcome; do not build accepted settings from a request.
/// A future approved encoder may project these fields without replacing their origin.
pub(crate) struct NativeVerdictProjection<'a> {
    pub identity: crate::shared::diagnostics::CaptureIdentity,
    pub sequence: std::num::NonZeroU64,
    pub tick: u64,
    pub source_sha256: [u8; 32],
    pub scenario_sha256: [u8; 32],
    pub outcome: Result<&'a FullDisplaySettings, &'static str>,
}
pub(crate) fn project_native_verdict(verdict: &FullDisplayVerdict) -> NativeVerdictProjection<'_> {
    NativeVerdictProjection {
        identity: verdict.identity,
        sequence: verdict.sequence,
        tick: verdict.tick,
        source_sha256: verdict.source_sha256,
        scenario_sha256: verdict.scenario_sha256,
        outcome: verdict.outcome.as_ref().map_err(|reason| *reason),
    }
}
