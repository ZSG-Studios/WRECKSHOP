//! Offline admission of independently sealed Windows Steady cadence evidence.
use super::{
    presentmon_health_readback::{LocalRecorder, local_final_receipt},
    presentation_pair::{Artifact, Common, EmbeddedAccounting, Incarnation, RoleCapture, TerminalLoss, read_pair},
};
use crate::strict;
use anyhow::{Context, Result, ensure};
use serde::Deserialize;
use serde_json::{Value, json};
use std::{
    fs::{self, File, Metadata},
    num::NonZeroU32,
    path::{Component, Path, PathBuf},
};

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Binding {
    schema_version: u32,
    scope: String,
    run_directory: PathBuf,
    source_receipt: Reference,
    launcher_result_sha256: String,
    host_trace_sha256: String,
    boot_qpc_id: String,
    qpc_hz: u64,
    opening_tick: u64,
    display_hz: u32,
    reviewed_local_sha256: String,
    stock_sha256: String,
    a: Value,
    b: Value,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Reference {
    path: PathBuf,
    sha256: String,
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Original {
    pid: NonZeroU32,
    capture: String,
    birth_filetime: u64,
    exit_filetime: u64,
}

impl Original {
    fn witness(&self) -> Incarnation<'_> {
        Incarnation {
            pid: self.pid,
            capture: &self.capture,
            birth_filetime: self.birth_filetime,
            exit_filetime: self.exit_filetime,
        }
    }
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Role {
    role: String,
    attempt: u32,
    incarnation: Original,
    tracer_incarnation: Original,
    pf1_trace_sha256: String,
    baseline_epoch: u64,
    verified_swapchain: u64,
    surface_receipt: Reference,
    running: Reference,
    native_exit: Reference,
    client_terminal: Reference,
    client_stdout: Reference,
    client_stderr: Reference,
    session_name: String,
    argv: Vec<String>,
    capture_first_qpc: u64,
    capture_last_qpc: u64,
    coverage_receipt: Reference,
    csv: Reference,
    terminal: Reference,
    stdout: Reference,
    stderr: Reference,
}

impl Role {
    fn tracer_outputs(&self) -> [&Reference; 4] {
        [&self.csv, &self.terminal, &self.stdout, &self.stderr]
    }
}

fn digest_shape(value: &str) -> bool {
    value.len() == 64 && value.bytes().all(|byte| byte.is_ascii_hexdigit())
}

fn redirected(metadata: &Metadata) -> bool {
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        const FILE_ATTRIBUTE_REPARSE_POINT: u32 = 0x400;
        metadata.file_attributes() & FILE_ATTRIBUTE_REPARSE_POINT != 0
    }
    #[cfg(not(windows))]
    {
        metadata.file_type().is_symlink()
    }
}

fn ordinary(path: &Path, directory: bool) -> Result<()> {
    ensure!(
        path.is_absolute() && !path.components().any(|part| part == Component::ParentDir),
        "Expected an absolute evidence path without traversal"
    );
    for (index, ancestor) in path.ancestors().enumerate() {
        let metadata = fs::symlink_metadata(ancestor)
            .with_context(|| format!("Missing evidence path {}", ancestor.display()))?;
        ensure!(
            !redirected(&metadata) && if directory || index != 0 {
                metadata.is_dir()
            } else {
                metadata.is_file()
            },
            "Redirected or nonordinary evidence path {}", ancestor.display()
        );
    }
    Ok(())
}

fn checked_text(path: &Path, pin: &str) -> Result<String> {
    ordinary(path, false)?;
    let bytes = fs::read(path)?;
    ensure!(
        digest_shape(pin) && strict::digest(&bytes).eq_ignore_ascii_case(pin),
        "Evidence SHA-256 differs for {}", path.display()
    );
    String::from_utf8(bytes).context("Original evidence must be UTF-8")
}

struct Loaded<'a> {
    reference: &'a Reference,
    text: String,
}

impl Loaded<'_> {
    fn artifact(&self) -> Artifact<'_> {
        Artifact {
            path: &self.reference.path,
            sha256: &self.reference.sha256,
            text: &self.text,
        }
    }
}

impl Reference {
    fn load(&self) -> Result<Loaded<'_>> {
        Ok(Loaded { reference: self, text: checked_text(&self.path, &self.sha256)? })
    }
}

struct Accounting {
    value: Value,
    embedded: EmbeddedAccounting,
}

impl Accounting {
    fn new(value: Value) -> Self {
        let embedded = EmbeddedAccounting::from_record(&value);
        Self { value, embedded }
    }

    fn witness<'a>(&'a self, role: &'a Role) -> Result<TerminalLoss<'a>> {
        Ok(TerminalLoss {
            receipt: &self.embedded,
            terminal_sha256: &role.terminal.sha256,
            stdout_sha256: &role.stdout.sha256,
            stderr_sha256: &role.stderr.sha256,
            events_lost: strict::number(&self.value, "eventsLost")?,
            buffers_lost: strict::number(&self.value, "buffersLost")?,
            overflowed_presents: strict::number(&self.value, "overflowedPresents")?,
        })
    }
}

struct Evidence<'a> {
    role: &'a Role,
    surface: Loaded<'a>,
    running: Loaded<'a>,
    native_exit: Loaded<'a>,
    client_terminal: Loaded<'a>,
    client_stdout: Loaded<'a>,
    client_stderr: Loaded<'a>,
    coverage: Loaded<'a>,
    csv: Loaded<'a>,
    terminal: Loaded<'a>,
    stdout: Loaded<'a>,
    stderr: Loaded<'a>,
    argv: Vec<&'a str>,
    accounting: Option<Accounting>,
}

impl<'a> Evidence<'a> {
    fn load(role: &'a Role, expected: &str, binding: &Binding) -> Result<Self> {
        ensure!(role.role == expected && role.attempt == 1, "Crossed original role or attempt");
        let argv: Vec<&str> = role.argv.iter().map(String::as_str).collect();
        let [csv, terminal, stdout, stderr] = role.tracer_outputs().map(Reference::load);
        let (csv, terminal, stdout, stderr) = (csv?, terminal?, stdout?, stderr?);
        let recorder = LocalRecorder {
            reviewed_sha256: &binding.reviewed_local_sha256,
            stock_sha256: &binding.stock_sha256,
            native_pid: role.incarnation.pid,
            session_name: &role.session_name,
            argv: &argv,
        };
        let accounting = local_final_receipt(
            &recorder, &terminal.artifact(), &stdout.artifact(), &stderr.artifact(), &csv.artifact(),
        )?.map(Accounting::new);
        Ok(Self {
            role, csv, terminal, stdout, stderr, argv, accounting,
            surface: role.surface_receipt.load()?,
            running: role.running.load()?,
            native_exit: role.native_exit.load()?,
            client_terminal: role.client_terminal.load()?,
            client_stdout: role.client_stdout.load()?,
            client_stderr: role.client_stderr.load()?,
            coverage: role.coverage_receipt.load()?,
        })
    }

    fn witness<'b>(&'b self, binding: &'b Binding) -> Result<RoleCapture<'b>> {
        let role = self.role;
        Ok(RoleCapture {
            role: &role.role,
            attempt: role.attempt,
            incarnation: role.incarnation.witness(),
            tracer_incarnation: role.tracer_incarnation.witness(),
            pf1_trace_sha256: &role.pf1_trace_sha256,
            baseline_epoch: role.baseline_epoch,
            verified_swapchain: role.verified_swapchain,
            surface_receipt: self.surface.artifact(),
            running: self.running.artifact(),
            native_exit: self.native_exit.artifact(),
            client_terminal: self.client_terminal.artifact(),
            client_stdout: self.client_stdout.artifact(),
            client_stderr: self.client_stderr.artifact(),
            tool_sha256: &binding.reviewed_local_sha256,
            tool_version: "2.6.1",
            boot_qpc_id: &binding.boot_qpc_id,
            session_name: &role.session_name,
            argv: &self.argv,
            capture_first_qpc: role.capture_first_qpc,
            capture_last_qpc: role.capture_last_qpc,
            coverage_receipt: self.coverage.artifact(),
            csv: self.csv.artifact(),
            terminal: self.terminal.artifact(),
            stdout: self.stdout.artifact(),
            stderr: self.stderr.artifact(),
            sampled_health: None,
            terminal_loss: self.accounting.as_ref().map(|receipt| receipt.witness(role)).transpose()?,
        })
    }
}

fn decode_role(value: Value) -> Result<Option<Role>> {
    serde_json::from_value(value).context("Invalid original role binding")
}

fn unique_outputs(roles: [Option<&Role>; 2]) -> Result<()> {
    if let [Some(a), Some(b)] = roles {
        ensure!(
            a.incarnation.pid != b.incarnation.pid
                && !a.incarnation.capture.eq_ignore_ascii_case(&b.incarnation.capture)
                && !a.session_name.eq_ignore_ascii_case(&b.session_name),
            "A and B reuse a role identity or recorder session"
        );
    }
    let mut seen = Vec::<PathBuf>::new();
    for role in roles.into_iter().flatten() {
        for artifact in role.tracer_outputs() {
            // Missing or invalid artifacts are handled by that role's own reader.
            if ordinary(&artifact.path, false).is_err() { continue; }
            let Ok(path) = fs::canonicalize(&artifact.path) else { continue };
            ensure!(
                !seen.iter().any(|prior| prior == &path ||
                    prior.to_string_lossy().eq_ignore_ascii_case(&path.to_string_lossy())),
                "A recorder output has more than one binding"
            );
            seen.push(path);
        }
    }
    Ok(())
}

pub(crate) fn write_report(binding_path: &Path, binding_sha256: &str, report_path: &Path) -> Result<()> {
    let text = checked_text(binding_path, binding_sha256)?;
    let wire = strict::parse(&text)?;
    ensure!(wire.get("a").is_some() && wire.get("b").is_some(), "Both role slots must be explicit");
    let mut binding: Binding = serde_json::from_value(wire)?;
    ensure!(
        binding.schema_version == 1 && binding.scope == "steady-os-cadence-input"
            && digest_shape(&binding.reviewed_local_sha256) && digest_shape(&binding.stock_sha256)
            && !binding.reviewed_local_sha256.eq_ignore_ascii_case(&binding.stock_sha256)
            && !binding.boot_qpc_id.is_empty(),
        "Invalid Steady cadence scope, boot clock or approved recorder identities"
    );
    ordinary(&binding.run_directory, true)?;
    ensure!(
        report_path.is_absolute() && report_path.file_name().is_some()
            && !report_path.components().any(|part| part == Component::ParentDir),
        "Expected an absolute create-only cadence report path"
    );
    ordinary(report_path.parent().context("Missing report directory")?, true)?;
    let source = binding.source_receipt.load()?;
    let common = Common {
        source_receipt: source.artifact(),
        launcher_sha256: &binding.launcher_result_sha256,
        host_trace_sha256: &binding.host_trace_sha256,
        boot_qpc_id: &binding.boot_qpc_id,
        tool_sha256: &binding.reviewed_local_sha256,
        qpc_hz: binding.qpc_hz,
        opening_tick: binding.opening_tick,
        display_hz: binding.display_hz,
    };
    let roles = [decode_role(std::mem::take(&mut binding.a)), decode_role(std::mem::take(&mut binding.b))];
    unique_outputs(roles.each_ref().map(|role| role.as_ref().ok().and_then(Option::as_ref)))?;
    let evidence = std::array::from_fn::<_, 2, _>(|index| match &roles[index] {
        Ok(role) => role.as_ref().map(|role| Evidence::load(role, ["A", "B"][index], &binding)).transpose(),
        Err(error) => Err(anyhow::anyhow!("{error:#}")),
    });
    let witnesses = evidence.each_ref().map(|entry| match entry {
        Ok(value) => value.as_ref().map(|role| role.witness(&binding)).transpose(),
        Err(error) => Err(anyhow::anyhow!("{error:#}")),
    });
    let mut report = read_pair(
        &binding.run_directory, &common,
        witnesses[0].as_ref().ok().and_then(Option::as_ref),
        witnesses[1].as_ref().ok().and_then(Option::as_ref),
    )?;
    for (index, witness) in witnesses.iter().enumerate() {
        let outcome = &mut report["clients"][index];
        if let Err(error) = witness {
            outcome["verdict"] = json!("Refused");
            outcome["reason"] = json!(format!("{error:#}"));
        }
        if let Ok(Some(entry)) = &evidence[index] {
            if let Some(accounting) = &entry.accounting
                && outcome["verdict"] != "Refused"
            {
                outcome["finalAccounting"] = json!({
                    "sha256": accounting.embedded.sha256(),
                    "receiptUtf8": accounting.embedded.utf8(),
                    "receipt": accounting.value,
                });
            }
        }
    }
    report["bindingSha256"] = json!(strict::digest(text.as_bytes()));
    let bytes = serde_json::to_vec_pretty(&report)?;
    use std::io::Write;
    File::create_new(report_path)?.write_all(&bytes)?;
    Ok(())
}
