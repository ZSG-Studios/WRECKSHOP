//! DB102 source proposal. Include only for Windows debug server supervised ordinary Full.
#![cfg(all(windows, debug_assertions, feature = "server"))]
#[path = "fixture_owned.rs"]
mod owned;
use crate::server::live::full_display_handoff::{NativeHostScope, ReadyDisplayRequest};
use crate::server::live::{
    FullDisplayRequest, FullDisplaySettings, FullDisplaySource, FullDisplayVerdict,
};
use serde::Deserialize;
use sha2::{Digest, Sha256};
use std::{
    fs,
    io::Read,
    num::NonZeroU64,
    path::{Path, PathBuf},
    sync::{
        Mutex, TryLockError,
        mpsc::{self, Receiver, SyncSender, TryRecvError, TrySendError},
    },
};
const REQUEST: &str = "full-display-request.json";
const RESULT: &str = "full-display-result.json";
const LIMIT: usize = 4096;

/// Only the existing supervised fixture owner constructs this from its actual
/// staged Full context and independent original scenario selection before Host startup.
/// No runtime command, inferred role/profile or externally supplied path is accepted.
pub(crate) struct OrdinaryFullSelection {
    scope: NativeHostScope,
    scenario: [u8; 32],
    ready: Mutex<Receiver<Result<ReadyDisplayRequest, String>>>,
    verdict: SyncSender<FullDisplayVerdict>,
    consumed: bool,
    result_submitted: bool,
}
/// Owned by the EXISTING fixture IO/lifetime driver, never installed as a game system.
/// Drop closes the original held files/ancestor leases and both finite channels.
pub(crate) struct FullFixtureStorage {
    root: PathBuf,
    leases: owned::Leases,
    run: String,
    session: String,
    host: u64,
    scenario: [u8; 32],
    ready: SyncSender<Result<ReadyDisplayRequest, String>>,
    verdict: Receiver<FullDisplayVerdict>,
    request_taken: bool,
    result_taken: bool,
    request_digest: Option<[u8; 32]>,
}
fn err(s: &str) -> String {
    s.to_owned()
}
fn nz(n: u64) -> Result<NonZeroU64, String> {
    if n > i64::MAX as u64 {
        return Err(err("Full integer outside original signed range"));
    }
    NonZeroU64::new(n).ok_or_else(|| err("Full positive integer missing"))
}
fn digest(s: &str) -> Result<[u8; 32], String> {
    if s.len() != 64
        || !s
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'A'..=b'F').contains(&b))
    {
        return Err(err("Full digest shape differs"));
    }
    let mut out = [0; 32];
    for (i, v) in out.iter_mut().enumerate() {
        *v =
            u8::from_str_radix(&s[i * 2..i * 2 + 2], 16).map_err(|_| err("Full digest invalid"))?;
    }
    if out == [0; 32] {
        return Err(err("Full digest unavailable"));
    }
    Ok(out)
}
/// This function is the additive explicit ordinary-Full selection, NOT a Mode variant.
/// It is called only by the designated supervised fixture owner, not by ST40 or JSON.
/// The run label identifies the already selected run; no data field supplies a path.
pub(crate) fn select_supervised_ordinary_full(
    run_label: &str,
    scope: NativeHostScope,
    scenario: [u8; 32],
) -> Result<(OrdinaryFullSelection, FullFixtureStorage), String> {
    if scenario == [0; 32] || scope.run.is_empty() || scope.session.is_empty() || scope.host == 0 {
        return Err(err("Original Full startup context unavailable"));
    }
    let cwd = std::env::current_dir().map_err(|_| err("Existing staged context unavailable"))?;
    if cwd.file_name() != Some(std::ffi::OsStr::new("movement"))
        || cwd.parent().and_then(Path::file_name) != Some(std::ffi::OsStr::new("stage"))
    {
        return Err(err("Full requires existing staged movement context"));
    }
    let root = cwd
        .parent()
        .and_then(Path::parent)
        .ok_or_else(|| err("Full run missing"))?
        .to_path_buf();
    if root.file_name().and_then(|s| s.to_str()) != Some(run_label) {
        return Err(err("Actual selected Full run differs"));
    }
    let (stamp, leg) = run_label
        .rsplit_once("-s1-full")
        .ok_or_else(|| err("Full run label differs"))?;
    if stamp.len() < 19
        || leg.is_empty()
        || !leg.bytes().all(|b| b.is_ascii_digit())
        || !stamp.as_bytes()[..19].iter().enumerate().all(|(i, b)| {
            if [4, 7, 13, 16].contains(&i) {
                *b == b'-'
            } else if i == 10 {
                *b == b'_'
            } else {
                b.is_ascii_digit()
            }
        })
    {
        return Err(err("Full run label malformed"));
    }
    let tail = &stamp.as_bytes()[19..];
    if !tail.is_empty()
        && (tail.len() < 3 || tail[0] != b'_' || !tail[1..].iter().all(u8::is_ascii_digit))
    {
        return Err(err("Full timestamp suffix differs"));
    }
    let mut parent = root.clone();
    for name in ["multiplayer", "movement", "experiences", "testing", ".data"] {
        parent = parent
            .parent()
            .ok_or_else(|| err("Full ancestry missing"))?
            .to_path_buf();
        if parent.file_name() != Some(std::ffi::OsStr::new(name)) {
            return Err(err("Full run outside existing testing area"));
        }
    }
    let mut leases = owned::Leases::new();
    leases.ancestors(&root)?;
    let (ready_tx, ready_rx) = mpsc::sync_channel(1);
    let (verdict_tx, verdict_rx) = mpsc::sync_channel(1);
    let storage = FullFixtureStorage {
        root,
        leases,
        run: scope.run.clone(),
        session: scope.session.clone(),
        host: scope.host,
        scenario,
        ready: ready_tx,
        verdict: verdict_rx,
        request_taken: false,
        result_taken: false,
        request_digest: None,
    };
    Ok((
        OrdinaryFullSelection {
            scope,
            scenario,
            ready: Mutex::new(ready_rx),
            verdict: verdict_tx,
            consumed: false,
            result_submitted: false,
        },
        storage,
    ))
}
impl OrdinaryFullSelection {
    pub(crate) fn scenario_sha256(&self) -> [u8; 32] {
        self.scenario
    }
    pub(crate) fn host_scope(&self) -> &NativeHostScope {
        &self.scope
    }
    /// No file operation, sleep, wait or blocking receive on the game side.
    pub(crate) fn take_ready_request(&mut self) -> Result<Option<ReadyDisplayRequest>, String> {
        if self.consumed {
            return Ok(None);
        }
        let rx = match self.ready.try_lock() {
            Ok(rx) => rx,
            Err(TryLockError::WouldBlock) => return Ok(None),
            Err(_) => return Err(err("Full receiver lost")),
        };
        match rx.try_recv() {
            Ok(value) => {
                self.consumed = true;
                value.map(Some)
            }
            Err(TryRecvError::Empty) => Ok(None),
            Err(TryRecvError::Disconnected) => Err(err("Full fixture owner closed")),
        }
    }
    /// Compatibility for ST40's retained actual native return. Copies ONLY that
    /// actual typed verdict, never request/Expected. Call immediately between
    /// updates after native return; a teardown-only caller is too late.
    pub(crate) fn publish_native_verdict(
        &mut self,
        actual: &FullDisplayVerdict,
    ) -> Result<(), String> {
        let retained = FullDisplayVerdict {
            identity: actual.identity,
            sequence: actual.sequence,
            tick: actual.tick,
            source_sha256: actual.source_sha256,
            scenario_sha256: actual.scenario_sha256,
            outcome: actual.outcome.clone(),
        };
        self.submit_native_verdict(retained)
    }
    /// Move the TRUE returned native verdict once; no clone of requested settings.
    pub(crate) fn submit_native_verdict(
        &mut self,
        verdict: FullDisplayVerdict,
    ) -> Result<(), String> {
        if self.result_submitted {
            return Err(err("Full native result already submitted"));
        }
        self.result_submitted = true;
        self.verdict
            .try_send(verdict)
            .map_err(|_| err("Full result channel full or closed; evidence unavailable"))
    }
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WireSettings {
    run: String,
    session: String,
    host: u64,
    viewer_b: u64,
    anchor: u64,
    fences: [u64; 3],
    trigger_ticks: [u64; 3],
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WireAdmission {
    sequence: u64,
    tick: u64,
    peer: u64,
    epoch: u64,
    player: u64,
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WireCommit {
    sequence: u64,
    tick: u64,
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct WireRequest {
    schema: u32,
    mode: String,
    scenario_sha256: String,
    expected: WireSettings,
    admission: WireAdmission,
    anchor_source: WireCommit,
    anchor_lead_ticks: u64,
}
impl FullFixtureStorage {
    fn bounded(&mut self, leaf: &str) -> Result<Option<Vec<u8>>, String> {
        // Private call sites below provide only the two fixed constants.
        if leaf != REQUEST && leaf != RESULT {
            return Err(err("Unknown Full leaf"));
        }
        let path = self.root.join(leaf);
        if !path
            .try_exists()
            .map_err(|_| err("Full fixed leaf unavailable"))?
        {
            return Ok(None);
        }
        let Some(mut f) = self.leases.full_ready_file(&path)? else {
            return Ok(None);
        };
        let length = f
            .metadata()
            .map_err(|_| err("Full metadata unavailable"))?
            .len();
        if length == 0 || length > LIMIT as u64 {
            return Err(err("Full fixed record bound differs"));
        }
        let mut bytes = vec![0; length as usize];
        f.read_exact(&mut bytes)
            .map_err(|_| err("Full fixed record incomplete"))?;
        Ok(Some(bytes))
    }
    fn decode_request(&self, bytes: &[u8]) -> Result<ReadyDisplayRequest, String> {
        let wire: WireRequest =
            serde_json::from_slice(bytes).map_err(|_| err("Full request schema invalid"))?;
        let w = wire.expected;
        let a = wire.admission;
        let c = wire.anchor_source;
        if wire.schema != 1
            || wire.mode != "Full"
            || digest(&wire.scenario_sha256)? != self.scenario
            || wire.anchor_lead_ticks != 2700
            || w.run != self.run
            || w.session != self.session
            || w.host != self.host
            || w.run.len() > 128
            || w.session.len() > 128
            || c.tick.checked_add(2700) != Some(w.anchor)
            || a.player != w.viewer_b
            || a.tick
                >= w.anchor
                    .checked_add(1214)
                    .ok_or_else(|| err("Full base overflow"))?
        {
            return Err(err("Full authored source/context differs"));
        }
        for n in [
            a.sequence, a.tick, a.peer, a.epoch, a.player, c.sequence, c.tick,
        ] {
            nz(n)?;
        }
        for (i, (wake, fence)) in [(1240, 1280), (1320, 1360), (1400, 1440)]
            .into_iter()
            .enumerate()
        {
            if w.anchor.checked_add(wake) != Some(w.trigger_ticks[i])
                || w.anchor.checked_add(fence) != Some(w.fences[i])
            {
                return Err(err("Full original windows differ"));
            }
            nz(w.trigger_ticks[i])?;
            nz(w.fences[i])?;
        }
        let source_sha256: [u8; 32] = Sha256::digest(bytes).into();
        let expected = FullDisplaySettings {
            run: w.run,
            session: w.session,
            host: nz(w.host)?,
            viewer_b: nz(w.viewer_b)?,
            anchor: nz(w.anchor)?,
            fences: w.fences,
            trigger_ticks: w.trigger_ticks,
        };
        let request = FullDisplayRequest {
            expected,
            source_sha256,
            scenario_sha256: self.scenario,
            admission: FullDisplaySource::Admission {
                sequence: a.sequence,
                tick: a.tick,
                peer: a.peer,
                epoch: a.epoch,
                player: a.player,
            },
            anchor_source: FullDisplaySource::Commit {
                sequence: c.sequence,
                tick: c.tick,
            },
        };
        Ok(ReadyDisplayRequest {
            request,
            byte_length: bytes.len(),
            actual_bytes_sha256: source_sha256,
            frozen_anchor_lead_ticks: 2700,
            scenario_sha256: self.scenario,
            independently_reviewed_scenario_sha256: self.scenario,
        })
    }
    /// Existing fixture IO owner invokes this off the app/fixed schedule. It
    /// performs one bounded opportunity, no polling loop or new timeout/thread.
    pub(crate) fn service_storage_once(&mut self) -> Result<(), String> {
        if !self.request_taken {
            match self.bounded(REQUEST) {
                Ok(None) => {}
                result => {
                    self.request_taken = true;
                    let decoded = result.and_then(|bytes| {
                        self.decode_request(&bytes.ok_or_else(|| err("Full request disappeared"))?)
                    });
                    if let Ok(value) = &decoded {
                        self.request_digest = Some(value.actual_bytes_sha256);
                    }
                    self.ready
                        .try_send(decoded)
                        .map_err(|_| err("Full ready receiver closed"))?;
                }
            }
        }
        if !self.result_taken {
            match self.verdict.try_recv() {
                Ok(verdict) => {
                    self.result_taken = true;
                    self.publish_native_verdict(verdict)?;
                }
                Err(TryRecvError::Empty) => {}
                Err(TryRecvError::Disconnected) => return Err(err("Full game receiver closed")),
            }
        }
        Ok(())
    }
    fn publish_native_verdict(&mut self, v: FullDisplayVerdict) -> Result<(), String> {
        if !matches!(v.identity.role, crate::shared::diagnostics::Role::Authority)
            || v.identity.run_id.to_string() != self.run
            || v.identity.session_id.to_string() != self.session
            || v.identity.process != self.host
            || v.scenario_sha256 != self.scenario
            || Some(v.source_sha256) != self.request_digest
        {
            return Err(err("Full native verdict belongs to another source"));
        }
        let hex = |b: [u8; 32]| b.iter().map(|v| format!("{v:02X}")).collect::<String>();
        let outcome = match v.outcome {
            Ok(s) => {
                serde_json::json!({"kind":"Ok","accepted":{"run":s.run,"session":s.session,"host":s.host.get(),"viewer_b":s.viewer_b.get(),"anchor":s.anchor.get(),"fences":s.fences,"trigger_ticks":s.trigger_ticks}})
            }
            Err(reason) => serde_json::json!({"kind":"Err","reason":reason}),
        };
        let payload = serde_json::json!({"identity":{"run_id":v.identity.run_id,"session_id":v.identity.session_id,"process":v.identity.process,"role":"authority"},"sequence":v.sequence.get(),"tick":v.tick,"source_sha256":hex(v.source_sha256),"scenario_sha256":hex(v.scenario_sha256),"outcome":outcome});
        let bytes =
            serde_json::to_vec(&payload).map_err(|_| err("Full native result encoding failed"))?;
        if bytes.is_empty() || bytes.len() > LIMIT {
            return Err(err("Full native result exceeds bound"));
        }
        owned::publish_full(&self.root, &bytes)
    }
    /// Stop boundary: drain ONLY an actual already-submitted native result.
    /// Never read, decode, deliver or adopt a new request during closure.
    pub(crate) fn drain_submitted_result_on_close(&mut self) -> Result<(), String> {
        if self.result_taken {
            return Ok(());
        }
        match self.verdict.try_recv() {
            Ok(verdict) => {
                self.result_taken = true;
                self.publish_native_verdict(verdict)
            }
            Err(_) => Err(err(
                "Ordinary Full closed without an actual submitted native result",
            )),
        }
    }

    /// IO-owner acquisition only. A consumer must still decode the actual native
    /// projection and match the independent original persisted Host journal via DB100.
    pub(crate) fn acquire_result_bytes(&mut self) -> Result<Option<Vec<u8>>, String> {
        self.bounded(RESULT)
    }
}
