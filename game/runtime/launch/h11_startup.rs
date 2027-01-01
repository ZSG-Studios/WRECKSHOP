//! Original supervised H11 developer data only. No file IO or mode inference.
//! Selection is not independent evidence of a baseline, scope, pause or closure.
#[cfg(all(feature = "server", not(feature = "gameplay-trial")))]
use crate::shared::diagnostics::{CaptureIdentity, Role};
const FIELD: &str = "WRECKSHOP_H11_SELECTION";
#[cfg(not(feature = "gameplay-trial"))]
#[derive(serde::Deserialize)]
#[serde(deny_unknown_fields)]
struct Supplied {
    schema: u32,
    kind: String,
    run_label: String,
    run: u64,
    session: u64,
    host: u64,
    capture: u64,
    role: String,
    attempt: u32,
    open_seconds: u32,
    aligned_tick: u64,
}
#[cfg(not(feature = "gameplay-trial"))]
fn id(name: &str) -> Result<u64, String> {
    let text = std::env::var(name).map_err(|_| "H11 original capture unavailable")?;
    if text.is_empty() || !text.bytes().all(|b| b.is_ascii_digit())
        || (text.len() > 1 && text.starts_with('0')) {
        return Err("H11 original capture malformed".into());
    }
    let value = text.parse::<u64>().map_err(|_| "H11 original capture overflow")?;
    if value == 0 || value > i64::MAX as u64 {
        return Err("H11 original capture outside range".into());
    }
    Ok(value)
}
#[cfg(not(feature = "gameplay-trial"))]
fn supplied(role: &str) -> Result<Option<Supplied>, String> {
    let Some(raw) = std::env::var_os(FIELD) else { return Ok(None); };
    for conflict in ["WRECKSHOP_ORDINARY_FULL_SELECTION", "WRECKSHOP_CONTACT_DENIAL_SELECTION",
        "WRECKSHOP_FRAME_CONTROL"] {
        if std::env::var_os(conflict).is_some() {
            return Err("H11 conflicts with another original exercise".into());
        }
    }
    let text = raw.to_str().ok_or("H11 selection is not UTF8")?;
    if text.is_empty() || text.len() > 2048 {
        return Err("H11 selection bound differs".into());
    }
    let wire: Supplied = serde_json::from_str(text).map_err(|_| "H11 selection schema differs")?;
    if wire.schema != 1 || wire.kind != "SupervisedH11" || wire.role != role
        || wire.attempt != 1 || wire.open_seconds != 30 || wire.aligned_tick != 1800
        || wire.run_label.is_empty() || wire.run_label.len() > 128
        || !wire.run_label.bytes().all(|b| b.is_ascii_alphanumeric() || matches!(b, b'-' | b'_'))
        || wire.run != id("WRECKSHOP_LIVE_RUN_ID")?
        || wire.session != id("WRECKSHOP_LIVE_SESSION_ID")?
        || wire.capture != id("WRECKSHOP_LIVE_PROCESS_ID")?
        || wire.host == 0 || wire.host > i64::MAX as u64
        || (role == "Host" && wire.host != wire.capture)
        || (role == "A" && wire.host == wire.capture) {
        return Err("H11 selection differs from original capture".into());
    }
    if std::env::var_os("WRECKSHOP_LIVE_TRACE").is_none_or(|v| v.is_empty()) {
        return Err("H11 requires its original supervised capture".into());
    }
    Ok(Some(wire))
}
/// Fail before role services on unrelated commands; selected trial never consumes H11.
pub(crate) fn validate_entry(args: &[std::ffi::OsString]) -> Result<(), String> {
    if std::env::var_os(FIELD).is_none() { return Ok(()); }
    // Reject contradictory requests before any ContactDenial/Full supplier may run.
    for conflict in ["WRECKSHOP_ORDINARY_FULL_SELECTION", "WRECKSHOP_CONTACT_DENIAL_SELECTION",
        "WRECKSHOP_FRAME_CONTROL"] {
        if std::env::var_os(conflict).is_some() {
            return Err("H11 conflicts with another original exercise".into());
        }
    }
    if cfg!(feature = "gameplay-trial") || args.first().is_none_or(|a| {
        a.as_os_str() != std::ffi::OsStr::new("--host") && a.as_os_str() != std::ffi::OsStr::new("--join")
    }) {
        return Err("H11 requires the original ordinary Host or Join".into());
    }
    Ok(())
}
#[cfg(all(feature = "server", not(feature = "gameplay-trial")))]
pub(crate) fn take_host(config: &super::ServerConfig) -> Result<Option<CaptureIdentity>, String> {
    let Some(wire) = supplied("Host")? else { return Ok(None); };
    if config.experience != "movement"
        || std::env::var_os("WRECKSHOP_HOST_QUIT_FILE").is_none_or(|v| v.is_empty()) {
        return Err("H11 requires its original supervised Movement Host".into());
    }
    Ok(Some(CaptureIdentity { run_id: wire.run, session_id: wire.session,
        process: wire.capture, role: Role::Authority }))
}
#[cfg(all(feature = "client", not(feature = "gameplay-trial")))]
pub(crate) fn take_client_a(config: &super::ClientConfig) -> Result<Option<crate::client::H11ClientA>, String> {
    let Some(wire) = supplied("A")? else { return Ok(None); };
    if config.experience != "movement" || config.script.is_none()
        || std::env::var_os("WRECKSHOP_CLIENT_QUIT_FILE").is_none_or(|v| v.is_empty())
        || std::env::var("WRECKSHOP_PRESENTATION_TRACE").as_deref() != Ok("1")
        || wire.run != id("WRECKSHOP_CAPTURE_RUN_ID")?
        || wire.session != id("WRECKSHOP_CAPTURE_SESSION_ID")?
        || wire.capture != id("WRECKSHOP_CAPTURE_PROCESS_ID")? {
        return Err("H11 requires its original supervised scripted A".into());
    }
    Ok(Some(crate::client::H11ClientA { run_id: wire.run, session_id: wire.session,
        capture_process: wire.capture }))
}