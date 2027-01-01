use super::{SteadyPresentationClient, SteadySources, VerifiedSteadyPresentation, number};
use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};
use std::{num::NonZeroU32, path::Path};

const WINDOW_NS: u64 = 60_000_000_000;

// Paths are resolved ordinary, immutable references supplied by the independent verifier.
// Equal content hashes are permitted for distinct empty streams.
pub(crate) struct Artifact<'a> {
    pub path: &'a Path,
    pub sha256: &'a str,
    pub text: &'a str,
}

impl Artifact<'_> {
    fn check(&self) -> Result<()> {
        ensure!(self.path.is_absolute() && crate::strict::digest(self.text.as_bytes())
            .eq_ignore_ascii_case(self.sha256), "Artifact path or digest differs");
        Ok(())
    }
}

#[derive(PartialEq, Eq)]
pub(crate) struct Incarnation<'a> {
    pub pid: NonZeroU32,
    pub capture: &'a str,
    pub birth_filetime: u64,
    pub exit_filetime: u64,
}

// Accounting is embedded by the verifier. Its digest identifies compact UTF-8
// receipt bytes, while the record itself binds the original terminal and streams.
pub(crate) struct EmbeddedAccounting {
    utf8: String,
    sha256: String,
}

impl EmbeddedAccounting {
    pub(crate) fn from_record(record: &Value) -> Self {
        let utf8 = record.to_string();
        let sha256 = crate::strict::digest(utf8.as_bytes());
        Self { utf8, sha256 }
    }

    pub(crate) fn utf8(&self) -> &str {
        &self.utf8
    }

    pub(crate) fn sha256(&self) -> &str {
        &self.sha256
    }

    fn record(&self) -> Result<Value> {
        ensure!(same_digest(&self.sha256, &crate::strict::digest(self.utf8.as_bytes())),
            "Embedded accounting digest differs");
        crate::strict::parse(&self.utf8)
    }
}

// This is an independently verified receipt, not deserialized tool self-report.
pub(crate) struct TerminalLoss<'a> {
    pub receipt: &'a EmbeddedAccounting,
    pub terminal_sha256: &'a str,
    pub stdout_sha256: &'a str,
    pub stderr_sha256: &'a str,
    pub events_lost: u64,
    pub buffers_lost: u64,
    pub overflowed_presents: u64,
}

pub(crate) struct Common<'a> {
    pub source_receipt: Artifact<'a>,
    pub launcher_sha256: &'a str,
    pub host_trace_sha256: &'a str,
    pub boot_qpc_id: &'a str,
    pub tool_sha256: &'a str,
    pub qpc_hz: u64,
    pub opening_tick: u64,
    pub display_hz: u32,
}

pub(crate) struct RoleCapture<'a> {
    pub role: &'a str,
    pub attempt: u32,
    pub incarnation: Incarnation<'a>,
    pub tracer_incarnation: Incarnation<'a>,
    pub pf1_trace_sha256: &'a str,
    pub baseline_epoch: u64,
    pub verified_swapchain: u64,
    pub surface_receipt: Artifact<'a>,
    pub running: Artifact<'a>,
    pub native_exit: Artifact<'a>,
    pub client_terminal: Artifact<'a>,
    pub client_stdout: Artifact<'a>,
    pub client_stderr: Artifact<'a>,
    pub tool_sha256: &'a str,
    pub tool_version: &'a str,
    pub boot_qpc_id: &'a str,
    pub session_name: &'a str,
    pub argv: &'a [&'a str],
    pub capture_first_qpc: u64,
    pub capture_last_qpc: u64,
    pub coverage_receipt: Artifact<'a>,
    pub csv: Artifact<'a>,
    pub terminal: Artifact<'a>,
    pub stdout: Artifact<'a>,
    pub stderr: Artifact<'a>,
    // Result of the owner-reviewed PresentMon 2.6.1 transcript health check.
    pub sampled_health: Option<Artifact<'a>>,
    pub terminal_loss: Option<TerminalLoss<'a>>,
}

fn same_digest(wanted: &str, actual: &str) -> bool {
    wanted.len() == 64 && wanted.bytes().all(|byte| byte.is_ascii_hexdigit())
        && wanted.eq_ignore_ascii_case(actual)
}

fn filetime(row: &Value, key: &str) -> Option<u64> {
    let text = row[key].as_str()?;
    let value: u64 = text.parse().ok()?;
    (text == value.to_string()).then_some(value)
}

fn bind_role(steady: &SteadySources, role: &str, capture: &RoleCapture<'_>) -> Result<Value> {
    ensure!(capture.role == role && capture.attempt == 1
        && capture.incarnation == capture.tracer_incarnation,
        "Crossed role, attempt or native incarnation");
    let id = &capture.incarnation;
    let original = steady.launcher["processes"].as_array().context("Missing launcher roles")?;
    let mut matches = original.iter().filter(|row| row["directory"] == role);
    let attempt = matches.next().context("Missing original client")?;
    ensure!(matches.next().is_none() && attempt["role"] == role && attempt["attempt"] == 1
        && attempt["pid"].as_u64() == Some(u64::from(id.pid.get()))
        && attempt["capture"] == id.capture && attempt["closed"] == true
        && attempt["cleanup_failed"] == false && attempt["code"] == 0
        && attempt["streams"].is_array()
        && id.birth_filetime > 0 && id.birth_filetime < id.exit_filetime
        && filetime(attempt, "birthId") == Some(id.birth_filetime)
        && filetime(attempt, "exitTime") == Some(id.exit_filetime),
        "Original client lifetime or drained closure differs");

    for (key, artifact) in [("runningSha256", &capture.running), ("exitSha256", &capture.native_exit)] {
        artifact.check()?;
        ensure!(same_digest(crate::strict::text(attempt, key)?, artifact.sha256),
            "Original client record digest differs");
        let row: Value = crate::strict::parse(artifact.text)?;
        ensure!(row["schema"] == 1 && row["capture"] == id.capture
            && row["pid"].as_u64() == Some(u64::from(id.pid.get())),
            "Original client record identity differs");
        if key == "exitSha256" {
            ensure!(row["code"] == 0 && filetime(&row, "birthId") == Some(id.birth_filetime)
                && filetime(&row, "exitTime") == Some(id.exit_filetime),
                "Original native exit differs");
        }
    }
    for artifact in [&capture.client_terminal, &capture.client_stdout, &capture.client_stderr] {
        artifact.check()?;
    }
    ensure!(same_digest(crate::strict::text(attempt, "terminal_sha256")?, capture.client_terminal.sha256),
        "Original client terminal digest differs");
    let terminal = crate::strict::parse(capture.client_terminal.text)?;
    let status = &terminal["capture_status"];
    ensure!(terminal["schema"] == 1 && terminal["code"] == 0 && terminal["cleanup_failed"] == false
        && number(&terminal, "pid")? == u64::from(id.pid.get())
        && status["capture"] == id.capture && number(status, "pid")? == u64::from(id.pid.get())
        && status["final"] == true && status["streams"] == attempt["streams"],
        "Original client terminal or capture status differs");
    let streams = status["streams"].as_array().context("Missing original streams")?;
    ensure!(streams.len() == 2, "Expected original stdout and stderr");
    for ((stream, name), artifact) in streams.iter().zip(["stdout", "stderr"])
        .zip([&capture.client_stdout, &capture.client_stderr]) {
        ensure!(stream["name"] == name && stream["state"] == "closed"
            && number(stream, "bytes")? == u64::try_from(artifact.text.len())?,
            "Original client stream did not drain at its sealed extent");
    }
    let client = &steady.manifest["clients"][if role == "A" { 0 } else { 1 }];
    ensure!(same_digest(crate::strict::text(client, "traceSha256")?, capture.pf1_trace_sha256)
        && number(client, "epoch")? == capture.baseline_epoch
        && capture.verified_swapchain != 0, "Client trace, epoch or surface differs");
    capture.surface_receipt.check()?;
    let surface = crate::strict::parse(capture.surface_receipt.text)?;
    ensure!(surface["role"] == role && surface["attempt"] == 1
        && number(&surface, "nativePid")? == u64::from(id.pid.get())
        && filetime(&surface, "birthId") == Some(id.birth_filetime)
        && number(&surface, "epoch")? == capture.baseline_epoch
        && number(&surface, "swapchain")? == capture.verified_swapchain
        && same_digest(crate::strict::text(&surface, "pf1TraceSha256")?, capture.pf1_trace_sha256)
        && same_digest(crate::strict::text(&surface, "clientStdoutSha256")?, capture.client_stdout.sha256)
        && same_digest(crate::strict::text(&surface, "clientStderrSha256")?, capture.client_stderr.sha256),
        "Surface or baseline receipt belongs to another client");
    Ok(surface)
}

fn bind_capture(common: &Common<'_>, capture: &RoleCapture<'_>) -> Result<()> {
    ensure!(capture.tool_version == "2.6.1" && same_digest(common.tool_sha256, capture.tool_sha256)
        && !common.boot_qpc_id.is_empty() && common.boot_qpc_id == capture.boot_qpc_id
        && !capture.session_name.is_empty(), "Tool or boot QPC identity differs");
    for artifact in [&capture.csv, &capture.terminal, &capture.stdout, &capture.stderr] {
        artifact.check()?;
    }
    let pid = capture.incarnation.pid.to_string();
    let csv_path = capture.csv.path.to_str().context("Nontext CSV path")?;
    let [pid_option, target, output_option, path, "--qpc_time", "--v2_metrics",
        "--no_console_stats", "--no_track_input", "--no_track_gpu", "--track_etw_status",
        "--timed", seconds, "--terminate_after_timed", "--terminate_on_proc_exit",
        "--session_name", session] = capture.argv else {
        anyhow::bail!("Unexpected tracer argument vector");
    };
    let seconds: u32 = seconds.parse().context("Invalid capture duration")?;
    ensure!(*pid_option == "--process_id" && *target == pid.as_str()
        && *output_option == "--output_file" && *path == csv_path
        && *session == capture.session_name && seconds > 0,
        "Tracer PID, output, session or duration differs");

    // Normalized by the independent verifier from the isolated tracer terminal.
    let terminal = crate::strict::parse(capture.terminal.text)?;
    ensure!(terminal["exitCode"] == 0 && terminal["streamsDrained"] == true
        && terminal.get("stopped").is_some_and(Value::is_null)
        && terminal["argv"] == json!(capture.argv) && terminal["sessionName"] == capture.session_name
        && same_digest(crate::strict::text(&terminal, "csvSha256")?, capture.csv.sha256)
        && same_digest(crate::strict::text(&terminal, "fileSha256")?, capture.tool_sha256)
        && same_digest(crate::strict::text(&terminal, "stdoutSha256")?, capture.stdout.sha256)
        && same_digest(crate::strict::text(&terminal, "stderrSha256")?, capture.stderr.sha256),
        "Tracer terminal or stream custody differs");
    if let Some(sampled) = &capture.sampled_health {
        sampled.check()?;
        let diagnostic = crate::strict::parse(sampled.text)?;
        ensure!(same_digest(crate::strict::text(&diagnostic, "terminalSha256")?, capture.terminal.sha256)
            && same_digest(crate::strict::text(&diagnostic, "stdoutSha256")?, capture.stdout.sha256)
            && same_digest(crate::strict::text(&diagnostic, "stderrSha256")?, capture.stderr.sha256),
            "Sampled health belongs to another tracer terminal");
        let health = &diagnostic["report"];
        ensure!(health["scope"] == "session-wide" && health["shutdownWarningsPresent"] == false
            && ["sampledEventsLost", "sampledBuffersLost", "sampledOverflowedPresents"]
                .iter().all(|key| health[*key] == 0),
            "Unhealthy or invalid PresentMon diagnostic");
    }
    Ok(())
}

struct Coverage<'a> {
    covers_window: bool,
    samples: Vec<super::presentmon::Sample<'a>>,
}

fn verify_coverage<'a>(steady: &SteadySources, capture: &RoleCapture<'a>) -> Result<Coverage<'a>> {
    capture.coverage_receipt.check()?;
    let coverage = crate::strict::parse(capture.coverage_receipt.text)?;
    ensure!(number(&coverage, "nativePid")? == u64::from(capture.incarnation.pid.get())
        && filetime(&coverage, "birthId") == Some(capture.incarnation.birth_filetime)
        && coverage["bootQpcId"] == capture.boot_qpc_id
        && number(&coverage, "qpcHz")? == steady.hz
        && number(&coverage, "firstQpc")? == capture.capture_first_qpc
        && number(&coverage, "lastQpc")? == capture.capture_last_qpc
        && same_digest(crate::strict::text(&coverage, "terminalSha256")?, capture.terminal.sha256)
        && same_digest(crate::strict::text(&coverage, "csvSha256")?, capture.csv.sha256),
        "Coverage proof belongs to another capture");
    let start = number(&steady.manifest["authority"], "startNs")?;
    let end = start.checked_add(WINDOW_NS).context("Window end overflow")?;
    let upper_origin = steady.origin_count.checked_add(steady.origin_gap)
        .context("QPC bracket overflow")?;
    // Exact outward checks against both possible origin edges. The existing
    // presentation analyser additionally verifies displayed (not CPU) edges.
    let scaled = |qpc: u64, origin: u64| (i128::from(qpc) - i128::from(origin)) * 1_000_000_000;
    let edge = |ns: u64| i128::from(ns).checked_mul(i128::from(steady.hz))
        .context("QPC window edge overflow");
    let covered = capture.capture_first_qpc < capture.capture_last_qpc
        && scaled(capture.capture_first_qpc, steady.origin_count) < edge(start)?
        && scaled(capture.capture_last_qpc, upper_origin) > edge(end)?;
    let samples = super::presentmon::read(capture.csv.text, capture.incarnation.pid.get())?;
    let mut lines = capture.csv.text.lines();
    lines.next();
    if let Some(row) = lines.next() {
        let hex = row.split(',').nth(2).context("Missing swapchain")?;
        let address = hex.strip_prefix("0x").or_else(|| hex.strip_prefix("0X"))
            .context("Invalid swapchain")?;
        ensure!(u64::from_str_radix(address, 16)? == capture.verified_swapchain,
            "CSV names another verified surface");
    }
    ensure!(samples.iter().all(|sample| (capture.capture_first_qpc..=capture.capture_last_qpc)
        .contains(&sample.cpu_qpc)), "CSV rows outside the closed capture");
    Ok(Coverage { covers_window: covered, samples })
}

fn unavailable(role: &str, reason: &str) -> Value {
    json!({"scope":"steady-os-presentation", "role":role, "attempt":1,
        "verdict":"Unavailable", "reason":reason})
}

fn reference_settings(reference: &Value, surface: &Value, role: &str, start: u64) -> Result<bool> {
    let client = &surface["reference"];
    if reference.is_null() || client.is_null() {
        return Ok(false);
    }
    ensure!(number(client, "startNs")? == start && number(client, "durationNs")? == WINDOW_NS
        && number(client, "renderWidth")? == 1280 && number(client, "renderHeight")? == 720
        && number(client, "outputWidth")? == 1280 && number(client, "outputHeight")? == 720
        && client["requestedPresentMode"] == "FIFO" && client["fixedDefaultQuality"] == true
        && client["visibleThroughout"] == true && client["unoccludedThroughout"] == true
        && client["focusStable"] == true
        && client["focusedThroughout"] == (reference["focusedRole"] == role),
        "Original client settings or visibility differ from the reference");
    if reference["focusedRole"] != role {
        ensure!(client["defaultUnfocusedUpdate"] == true, "Unfocused update mode differs");
    }
    Ok(true)
}

fn attach_observed(report: &mut Value, coverage: &Coverage<'_>, capture: &RoleCapture<'_>) {
    let mut modes = std::collections::BTreeSet::new();
    let mut sync_intervals = std::collections::BTreeSet::new();
    for sample in &coverage.samples {
        modes.insert(sample.present_mode);
        sync_intervals.insert(sample.sync_interval);
    }
    // Values cover the entire authenticated CSV, including outside witnesses.
    report["observedPresentModes"] = json!(modes);
    report["observedSyncIntervals"] = json!(sync_intervals);
    report["observedConfigurationScope"] = json!("retained-csv");
    report["outerCoverage"] = json!({
        "coversWindow": coverage.covers_window,
        "firstQpc":capture.capture_first_qpc.to_string(),
        "lastQpc":capture.capture_last_qpc.to_string(),
        "receiptSha256":capture.coverage_receipt.sha256,
    });
}

fn role_report(steady: &SteadySources, common: &Common<'_>, reference: &Value, role: &str,
               capture: Option<&RoleCapture<'_>>) -> Result<Value> {
    let Some(capture) = capture else {
        return Ok(unavailable(role, "Original role capture or terminal unavailable"));
    };
    let surface = bind_role(steady, role, capture)?;
    bind_capture(common, capture)?;
    let coverage = verify_coverage(steady, capture)?;
    let start = number(&steady.manifest["authority"], "startNs")?;
    let reference_bound = reference_settings(reference, &surface, role, start)?;
    let unqualified = |reason| {
        let mut report = unavailable(role, reason);
        attach_observed(&mut report, &coverage, capture);
        if reference_bound {
            report["referenceSettings"] = surface["reference"].clone();
            report["surfaceReceiptSha256"] = json!(capture.surface_receipt.sha256);
        }
        report
    };
    let Some(loss) = &capture.terminal_loss else {
        return Ok(unqualified("Terminal ETW loss was not independently accounted"));
    };
    let accounting = loss.receipt.record()?;
    ensure!(accounting["terminalLossAccounted"] == true
        && number(&accounting, "eventsLost")? == loss.events_lost
        && number(&accounting, "buffersLost")? == loss.buffers_lost
        && number(&accounting, "overflowedPresents")? == loss.overflowed_presents
        && same_digest(crate::strict::text(&accounting, "terminalSha256")?, loss.terminal_sha256)
        && same_digest(crate::strict::text(&accounting, "stdoutSha256")?, loss.stdout_sha256)
        && same_digest(crate::strict::text(&accounting, "stderrSha256")?, loss.stderr_sha256),
        "Loss receipt lacks final session accounting");
    ensure!(same_digest(loss.terminal_sha256, capture.terminal.sha256)
        && same_digest(loss.stdout_sha256, capture.stdout.sha256)
        && same_digest(loss.stderr_sha256, capture.stderr.sha256)
        && loss.events_lost == 0 && loss.buffers_lost == 0 && loss.overflowed_presents == 0,
        "Terminal loss accounting differs");
    if !coverage.covers_window {
        return Ok(unqualified("Closed tracer coverage misses a window edge"));
    }
    if !reference_bound {
        return Ok(unqualified("Original reference settings or whole-window proof unavailable"));
    }
    let mut report = super::steady_presentation_from_sources(steady, Some(VerifiedSteadyPresentation {
        client: if role == "A" { SteadyPresentationClient::A } else { SteadyPresentationClient::B },
        native_pid: capture.incarnation.pid,
        launcher_result_sha256: common.launcher_sha256,
        client_trace_sha256: capture.pf1_trace_sha256,
        qpc_hz: common.qpc_hz,
        csv_sha256: capture.csv.sha256,
        csv: capture.csv.text,
    }))?;
    report["attempt"] = json!(1);
    report["terminalLossReceiptSha256"] = json!(loss.receipt.sha256());
    report["referenceSettings"] = surface["reference"].clone();
    report["surfaceReceiptSha256"] = json!(capture.surface_receipt.sha256);
    attach_observed(&mut report, &coverage, capture);
    report["stallImpactRecovery"] = json!("Requires original witnessed impact and recovery");
    Ok(report)
}

fn role_outcome(steady: &SteadySources, common: &Common<'_>, reference: &Value, role: &str,
                capture: Option<&RoleCapture<'_>>) -> Value {
    match role_report(steady, common, reference, role, capture) {
        Ok(report) => report,
        Err(error) => json!({"scope":"steady-os-presentation", "role":role, "attempt":1,
            "verdict":"Refused", "reason":error.to_string()}),
    }
}

pub(crate) fn read_pair(run_dir: &Path, common: &Common<'_>, a: Option<&RoleCapture<'_>>,
                       b: Option<&RoleCapture<'_>>) -> Result<Value> {
    let steady = super::steady_sources(run_dir)?;
    common.source_receipt.check()?;
    let source = crate::strict::parse(common.source_receipt.text)?;
    let manifest = &steady.manifest;
    ensure!(source["runId"] == manifest["runId"] && source["sessionId"] == manifest["sessionId"]
        && source["bootQpcId"] == common.boot_qpc_id && number(&source, "qpcHz")? == common.qpc_hz
        && number(&source, "displayHz")? == u64::from(common.display_hz)
        && number(&source, "firstTick")? == common.opening_tick
        && same_digest(crate::strict::text(&source, "launcherResultSha256")?, common.launcher_sha256)
        && same_digest(crate::strict::text(&source, "hostTraceSha256")?, common.host_trace_sha256),
        "Source receipt belongs to another Steady run");
    ensure!(common.display_hz == 144 && common.qpc_hz == steady.hz && steady.hz != 0
        && common.opening_tick == number(&manifest["authority"], "firstTick")?
        && same_digest(crate::strict::text(&manifest["authority"], "traceSha256")?, common.host_trace_sha256)
        && same_digest(crate::strict::text(&manifest["launcherResult"], "Sha256")?, common.launcher_sha256),
        "Shared Steady run, profile or clock differs");
    let reference = &source["reference"];
    let start = number(&manifest["authority"], "startNs")?;
    if !reference.is_null() {
        ensure!(number(reference, "startNs")? == start && number(reference, "durationNs")? == WINDOW_NS
            && number(reference, "measuredRefreshMilliHz")? > 0
            && number(reference, "hostHz")? == 60 && number(reference, "hostTicks")? == 3600
            && reference["ordinaryFrozenBuild"] == true && reference["workloadVerified"] == true
            && reference["authorityCohortVerified"] == true
            && matches!(reference["focusedRole"].as_str(), Some("A" | "B")),
            "Shared reference conditions differ from the original window");
    }
    if let (Some(a), Some(b)) = (a, b) {
        ensure!(a.incarnation.pid != b.incarnation.pid && a.incarnation.capture != b.incarnation.capture
            && a.session_name != b.session_name, "Duplicate role identity or tracer session");
    }
    let refs: Vec<_> = [a, b].into_iter().flatten()
        .flat_map(|capture| [capture.csv.path, capture.terminal.path, capture.stdout.path, capture.stderr.path])
        .collect();
    for (index, path) in refs.iter().enumerate() {
        ensure!(!refs[..index].contains(path), "Reused tracer output path");
    }
    Ok(json!({
        "scope":"steady-os-presentation-pair", "runId":manifest["runId"], "sessionId":manifest["sessionId"],
        "displayHz":common.display_hz, "launcherResultSha256":common.launcher_sha256,
        "sourceReceiptSha256":common.source_receipt.sha256,
        "startNs":start, "durationNs":WINDOW_NS,
        "measuredRefreshMilliHz":reference["measuredRefreshMilliHz"], "focusedRole":reference["focusedRole"],
        "inputToVisible":"Unavailable", "crowdedClient":"Unavailable",
        "clients":[role_outcome(&steady,common,reference,"A",a), role_outcome(&steady,common,reference,"B",b)]
    }))
}
