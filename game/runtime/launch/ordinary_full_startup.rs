//! Native typed ordinary Full startup only. No args/environment/path selector.
#![cfg(all(windows, debug_assertions, feature = "server"))]
use super::{
    ServerConfig, fixture_io_owner::FixtureIoOwner,
    ordinary_full_fixture::select_supervised_ordinary_full,
};
use crate::server::live::full_display_handoff::NativeHostScope;
use std::{sync::atomic::Ordering, time::Duration};

/// Supplied only by the designated existing supervised fixture data owner.
/// The type does not come from request bytes, file presence or review envelopes.
pub(crate) struct OrdinaryFullStartup {
    pub run_label: String,
    pub actual_host_scope: NativeHostScope,
    pub independently_reviewed_scenario_sha256: [u8; 32],
}
/// Optional typed handoff at the ORIGINAL Host call site. This adds no executable command.
/// None is the exact ordinary run. The Some route never enters selected gameplay startup.
pub(crate) fn run_with_ordinary_full_selection(
    config: ServerConfig,
    selection: Option<OrdinaryFullStartup>,
) -> Result<(), String> {
    let Some(selected) = selection else {
        return crate::server::run(config);
    };
    let (frontend, mut storage) = crate::server::before_start(
        &config,
        select_supervised_ordinary_full(
            &selected.run_label,
            selected.actual_host_scope,
            selected.independently_reviewed_scenario_sha256,
        ),
    )?;
    // This is the SAME owned fixture-data mechanism, not a second worker.
    // Only the mutually exclusive explicit Full path supplies this job.
    let mut io = crate::server::before_start(
        &config,
        FixtureIoOwner::start(
            move |cancel| {
                while !cancel.load(Ordering::Acquire) {
                    storage.service_storage_once()?;
                    // Original fixture data polling cadence; no new deadline or game wait.
                    std::thread::sleep(Duration::from_millis(10));
                }
                storage.drain_submitted_result_on_close()
            },
            "ordinary Full fixture data owner unavailable",
        ),
    )?;
    // ST42 supplies actual recorder binding and immediate native owned-verdict submit.
    let app = crate::server::run_with_app(config, move || {
        Ok(crate::server::ordinary_full_app(frontend))
    });
    // Original app/recorder close precedes data close and the launcher's ReadClosed.
    // Preserve the original app failure; no hidden retry or new request at close.
    let closed = io.close();
    app.and(closed)
}

const STARTUP_SELECTION_FIELD: &str = "WRECKSHOP_ORDINARY_FULL_SELECTION";
#[derive(serde::Deserialize)]
#[serde(deny_unknown_fields)]
struct SuppliedFullSelection {
    schema: u32,
    kind: String,
    run_label: String,
    run: u64,
    session: u64,
    host: u64,
    scenario_sha256: String,
}
fn capture_id(name: &str) -> Result<u64, String> {
    let value = std::env::var(name)
        .map_err(|_| "Full original capture field unavailable")?
        .parse::<u64>()
        .map_err(|_| "Full original capture field invalid")?;
    if value == 0 || value > i64::MAX as u64 {
        return Err("Full original capture field outside range".into());
    }
    Ok(value)
}
fn supplied_digest(text: &str) -> Result<[u8; 32], String> {
    if text.len() != 64
        || !text
            .bytes()
            .all(|b| b.is_ascii_digit() || (b'A'..=b'F').contains(&b))
    {
        return Err("Original Full scenario pin malformed".into());
    }
    let mut out = [0; 32];
    for (i, v) in out.iter_mut().enumerate() {
        *v = u8::from_str_radix(&text[i * 2..i * 2 + 2], 16)
            .map_err(|_| "Original Full scenario pin invalid")?;
    }
    if out == [0; 32] {
        return Err("Original Full scenario pin unavailable".into());
    }
    Ok(out)
}
/// Called ONLY by ST43's existing Windows debug server Host arm. No file IO.
/// An absent field is the unchanged ordinary route. No other command calls this.
pub(crate) fn take_supplied_selection(
    config: &ServerConfig,
) -> Result<Option<OrdinaryFullStartup>, String> {
    let Some(raw) = std::env::var_os(STARTUP_SELECTION_FIELD) else {
        return Ok(None);
    };
    let text = raw.to_str().ok_or("Full selection field is not UTF8")?;
    if text.is_empty() || text.len() > 2048 {
        return Err("Full selection field bound differs".into());
    }
    if std::env::var_os("WRECKSHOP_LIVE_TRACE").is_none_or(|v| v.is_empty())
        || std::env::var_os("WRECKSHOP_HOST_QUIT_FILE").is_none_or(|v| v.is_empty())
    {
        return Err("Explicit Full requires its existing supervised Host capture context".into());
    }
    let wire: SuppliedFullSelection =
        serde_json::from_str(text).map_err(|_| "Explicit Full selection schema differs")?;
    if wire.schema != 1
        || wire.kind != "SupervisedOrdinaryFull"
        || config.experience != "movement"
        || wire.run_label.len() > 128
        || wire.run != capture_id("WRECKSHOP_LIVE_RUN_ID")?
        || wire.session != capture_id("WRECKSHOP_LIVE_SESSION_ID")?
        || wire.host != capture_id("WRECKSHOP_LIVE_PROCESS_ID")?
    {
        return Err("Explicit Full selection differs from original Host context".into());
    }
    // The DB102 constructor separately checks actual staged movement/run layout.
    // This data is a startup selection, not display adoption or B registration.
    Ok(Some(OrdinaryFullStartup {
        run_label: wire.run_label,
        actual_host_scope: NativeHostScope {
            run: wire.run.to_string(),
            session: wire.session.to_string(),
            host: wire.host,
        },
        independently_reviewed_scenario_sha256: supplied_digest(&wire.scenario_sha256)?,
    }))
}
