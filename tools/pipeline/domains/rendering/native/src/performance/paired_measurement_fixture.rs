//! Synthetic caller for the existing closed-run fixture. Never runtime evidence.
use super::write_json;
use crate::{
    strict,
    timing::{presentmon_health_readback::{LocalRecorder, local_final_receipt, sampled_receipt}, presentation_pair::*},
};
use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};
use std::{fs, num::NonZeroU32, path::{Path, PathBuf}};

const START: u64 = 15_008_333_333;
const SPAN: u64 = 60_000_000_000;
const HZ: u64 = 10_000_000;
const BOOT: &str = "synthetic-boot";
const TOOL: &str = "809C339627136CB618B1C702A330045614D90BED42A9A4C74F0D817D8142845A";
const HEALTHY: &str = "Started recording.\n[ETW Status] BufferFillPct=0.0% BuffersInUse=0 TotalBuffers=64 EventsLost=0 BuffersLost=0, OverflowedPresents=0\nStopped recording.\n";

struct Bytes {
    path: PathBuf,
    text: String,
    digest: String,
}

impl Bytes {
    fn new(root: &Path, name: &str, text: String) -> Self {
        let digest = strict::digest(text.as_bytes());
        Self { path: root.join(name), text, digest }
    }

    fn record(root: &Path, name: &str, record: Value) -> Self {
        Self::new(root, name, record.to_string())
    }

    fn artifact(&self) -> Artifact<'_> {
        Artifact { path: &self.path, sha256: &self.digest, text: &self.text }
    }
}

// The paired adapter checks text bytes. Never pass decoded UTF-16 in its place.
fn sampled_utf8(terminal: &Bytes, stdout: &[u8], stderr: &[u8]) -> Result<Value> {
    std::str::from_utf8(stdout).context("Paired fixture requires original UTF-8 stdout")?;
    std::str::from_utf8(stderr).context("Paired fixture requires original UTF-8 stderr")?;
    sampled_receipt(&terminal.text, stdout, stderr)
}

struct Role {
    name: &'static str,
    pid: NonZeroU32,
    chain: u64,
    last_qpc: u64,
    capture: String,
    trace: String,
    argv: Vec<String>,
    launch: Value,
    running: Bytes,
    exit: Bytes,
    client_terminal: Bytes,
    client_out: Bytes,
    client_err: Bytes,
    surface: Bytes,
    coverage: Bytes,
    csv: Bytes,
    terminal: Bytes,
    stdout: Bytes,
    stderr: Bytes,
    final_loss: EmbeddedAccounting,
}

impl Role {
    fn new(run: &Path, name: &'static str, pid: u32, step: u64, length: u32, span: u32, last_qpc: u64) -> Result<Self> {
        let root = run.join(name);
        let trace = strict::digest(&fs::read(run.join(format!("{name}.trace.jsonl")))?);
        let capture = format!("{pid:032x}");
        let identity = json!({"schema":1,"capture":capture,"pid":pid,"code":0,"birthId":"100","exitTime":"200"});
        let running = Bytes::record(&root, "running.json", identity.clone());
        let exit = Bytes::record(&root, "exit.json", identity);
        let client_out = Bytes::new(&root, "client-out", String::new());
        let client_err = Bytes::new(&root, "client-err", String::new());
        let streams = json!([{"name":"stdout","state":"closed","bytes":0},{"name":"stderr","state":"closed","bytes":0}]);
        let client_terminal = Bytes::record(&root, "client.json", json!({"schema":1,"pid":pid,
            "code":0,"cleanup_failed":false,"capture_status":{"capture":capture,"pid":pid,"final":true,"streams":streams}}));
        let launch = json!({"directory":name,"role":name,"attempt":1,"pid":pid,"capture":capture,
            "closed":true,"cleanup_failed":false,"code":0,"birthId":"100","exitTime":"200","streams":streams,
            "runningSha256":running.digest,"exitSha256":exit.digest,"terminal_sha256":client_terminal.digest});
        let chain = u64::from(pid);
        let surface = Bytes::record(&root, "surface.json", json!({"role":name,"attempt":1,
            "nativePid":pid,"birthId":"100","epoch":1,"swapchain":chain,"pf1TraceSha256":trace,
            "clientStdoutSha256":client_out.digest,"clientStderrSha256":client_err.digest,
            "reference":{"startNs":START,"durationNs":SPAN,"renderWidth":1280,"renderHeight":720,
                "outputWidth":1280,"outputHeight":720,"requestedPresentMode":"FIFO","fixedDefaultQuality":true,
                "visibleThroughout":true,"unoccludedThroughout":true,"focusStable":true,
                "focusedThroughout":name=="A","defaultUnfocusedUpdate":true}}));
        let mut csv = String::from(concat!(
            "Application,ProcessID,SwapChainAddress,PresentRuntime,SyncInterval,PresentFlags,AllowsTearing,",
            "PresentMode,CPUStartQPC,FrameTime,CPUBusy,CPUWait,DisplayLatency,DisplayedTime,",
            "AnimationError,AnimationTime,MsFlipDelay\n",
        ));
        use std::fmt::Write;
        for row in 0..=u64::from(length) {
            let qpc = 151_000_000 + row * step;
            let sync = if name == "B" && row == 10 { 2 } else { 1 };
            writeln!(csv,"fixture.exe,{pid},0x{chain:X},DXGI,{sync},0,0,Composed: Flip,{qpc},20,1,1,1,1,NA,NA,NA")?;
        }
        let csv = Bytes::new(&root, "display.csv", csv);
        let stdout = Bytes::new(&root, "tracer-out", HEALTHY.to_owned());
        let stderr = Bytes::new(&root, "tracer-err", String::new());
        let argv = ["--process_id", &pid.to_string(), "--output_file", csv.path.to_str().context("CSV path")?,
            "--qpc_time","--v2_metrics","--no_console_stats","--no_track_input","--no_track_gpu",
            "--track_etw_status","--timed",&span.to_string(),"--terminate_after_timed",
            "--terminate_on_proc_exit","--session_name",name].map(str::to_owned).to_vec();
        let terminal = Bytes::record(&root, "tracer.json", json!({"exitCode":0,"streamsDrained":true,
            "stopped":null,"argv":argv,"sessionName":name,"csvSha256":csv.digest,"fileSha256":TOOL,
            "stdoutSha256":stdout.digest,"stderrSha256":stderr.digest}));
        let coverage = Bytes::record(&root, "coverage.json", json!({"nativePid":pid,"birthId":"100",
            "bootQpcId":BOOT,"qpcHz":HZ,"firstQpc":150_000_000_u64,"lastQpc":last_qpc,
            "terminalSha256":terminal.digest,"csvSha256":csv.digest}));
        let final_loss = EmbeddedAccounting::from_record(&json!({"terminalLossAccounted":true,
            "terminalSha256":terminal.digest,"stdoutSha256":stdout.digest,"stderrSha256":stderr.digest,
            "eventsLost":0,"buffersLost":0,"overflowedPresents":0}));
        Ok(Self { name,pid:NonZeroU32::new(pid).context("Synthetic PID")?,chain,last_qpc,capture,trace,argv,
            launch,running,exit,client_terminal,client_out,client_err,surface,coverage,csv,terminal,stdout,stderr,final_loss })
    }

    fn role<'a>(&'a self, argv: &'a [&'a str], health: Option<&'a Bytes>, final_loss: bool) -> RoleCapture<'a> {
        let incarnation = || Incarnation { pid:self.pid,capture:&self.capture,birth_filetime:100,exit_filetime:200 };
        RoleCapture { role:self.name,attempt:1,incarnation:incarnation(),tracer_incarnation:incarnation(),
            pf1_trace_sha256:&self.trace,baseline_epoch:1,verified_swapchain:self.chain,surface_receipt:self.surface.artifact(),
            running:self.running.artifact(),native_exit:self.exit.artifact(),client_terminal:self.client_terminal.artifact(),
            client_stdout:self.client_out.artifact(),client_stderr:self.client_err.artifact(),
            tool_sha256:TOOL,tool_version:"2.6.1",boot_qpc_id:BOOT,session_name:self.name,argv,
            capture_first_qpc:150_000_000,capture_last_qpc:self.last_qpc,coverage_receipt:self.coverage.artifact(),
            csv:self.csv.artifact(),terminal:self.terminal.artifact(),stdout:self.stdout.artifact(),stderr:self.stderr.artifact(),
            sampled_health:health.map(Bytes::artifact),terminal_loss:final_loss.then(|| TerminalLoss {
                receipt:&self.final_loss,terminal_sha256:&self.terminal.digest,stdout_sha256:&self.stdout.digest,
                stderr_sha256:&self.stderr.digest,events_lost:0,buffers_lost:0,overflowed_presents:0,
            }),
        }
    }
}

fn local_marker_controls(run: &Path, role: &Role, argv: &[&str]) -> Result<Value> {
    // Synthetic identity pins only. No process or file is opened by these checks.
    let binding = LocalRecorder {
        reviewed_sha256: "133456789ABCDEF0133456789ABCDEF0133456789ABCDEF0133456789ABCDEF0",
        stock_sha256: TOOL,
        native_pid: role.pid,
        session_name: role.name,
        argv,
    };
    let zero = "WRECKSHOP_PRESENTMON_FINAL_V1 eventsLost=0 buffersLost=0 overflowedPresents=0";
    let output = |name: &str, suffix: &str| Bytes::new(run, name, format!("{HEALTHY}{suffix}"));
    let receipt = |name: &str, original: &Value, out: &Bytes| {
        let mut record = original.clone();
        record["stdoutSha256"] = json!(out.digest);
        Bytes::record(run, name, record)
    };
    let verify = |terminal: &Bytes, stdout: &Bytes, csv: &Bytes| {
        local_final_receipt(&binding, &terminal.artifact(), &stdout.artifact(),
                            &role.stderr.artifact(), &csv.artifact())
    };
    let mut original = strict::parse(&role.terminal.text)?;
    original["fileSha256"] = json!(binding.reviewed_sha256);
    let stdout = output("local-final-out", &format!("{zero}\r\n"));
    let terminal = receipt("local-final-terminal", &original, &stdout);
    let accepted = verify(&terminal, &stdout, &role.csv)?.context("Final zero not accounted")?;
    ensure!(accepted["terminalLossAccounted"] == true
        && accepted["terminalSha256"] == terminal.digest.as_str()
        && accepted["stdoutSha256"] == stdout.digest.as_str()
        && accepted["stderrSha256"] == role.stderr.digest.as_str()
        && accepted["eventsLost"] == 0 && accepted["buffersLost"] == 0
        && accepted["overflowedPresents"] == 0, "Final accounting record differs");

    let without_marker = receipt("local-without-marker", &original, &role.stdout);
    ensure!(verify(&without_marker, &role.stdout, &role.csv)?.is_none(),
        "Sampled silence credited final accounting");
    let refused = |suffix: &str, verdict: &str| -> Result<()> {
        let named = output("local-marker-control-out", suffix);
        let bound = receipt("local-marker-control-terminal", &original, &named);
        let error = verify(&bound, &named, &role.csv).err().context("Bad final marker accepted")?;
        ensure!(error.to_string().contains(verdict), "Unexpected marker refusal: {error:#}");
        Ok(())
    };
    refused(zero, "Incomplete final PresentMon line")?;
    refused("WRECKSHOP_PRESENTMON_FINAL_V1 eventsLost=0\n", "Missing final buffers")?;
    refused(&format!("{zero}\n{zero}\n"), "Duplicate final PresentMon marker")?;
    refused(&format!("{zero}\nlate output\n"), "Output follows final PresentMon marker")?;
    for key in ["eventsLost", "buffersLost", "overflowedPresents"] {
        refused(&format!("{}\n", zero.replace(&format!("{key}=0"), &format!("{key}=1"))),
                "final accounting reported loss")?;
    }
    refused(&format!("{}\n", zero.replace("eventsLost=0", "eventsLost=00")),
            "Noncanonical final PresentMon counter")?;
    let crossed_stream = verify(&without_marker, &stdout, &role.csv).err().context("Crossed stream accepted")?;
    ensure!(crossed_stream.to_string().contains("different output bytes"), "Wrong crossed stream refusal");
    let crossed_csv = Bytes::new(run, "other.csv", role.csv.text.clone());
    let error = verify(&terminal, &stdout, &crossed_csv).err().context("Crossed CSV accepted")?;
    ensure!(error.to_string().contains("session, CSV path"), "Wrong crossed CSV refusal");
    let mut altered = original.clone();
    altered["sessionName"] = json!("other-recorder");
    let crossed = receipt("crossed-session", &altered, &stdout);
    let error = verify(&crossed, &stdout, &role.csv).err().context("Crossed session accepted")?;
    ensure!(error.to_string().contains("session, CSV path"), "Wrong crossed session refusal");
    let mut altered = original.clone();
    altered["fileSha256"] = json!(binding.stock_sha256);
    let stock = receipt("stock-terminal", &altered, &stdout);
    let error = verify(&stock, &stdout, &role.csv).err().context("Stock marker credited")?;
    ensure!(error.to_string().contains("approved local PresentMon"), "Wrong stock image refusal");
    for (field, bad) in [("streamsDrained", json!(false)), ("exitCode", json!(1))] {
        let mut altered = original.clone();
        altered[field] = bad;
        let bad_terminal = receipt("unclean-terminal", &altered, &stdout);
        let error = verify(&bad_terminal, &stdout, &role.csv).err().context("Unclean terminal accepted")?;
        ensure!(error.to_string().contains("not clean and drained"), "Wrong terminal refusal");
    }
    Ok(json!({"syntheticOnly":true,"zeroAccounted":true,"absentUnqualified":true,
        "incompleteRefused":true,"duplicatesRefused":true,"crossedRefused":true,
        "nonzeroLossRefused":true,"partialTerminalRefused":true,"stockImageRefused":true}))
}

const FILE_LOCAL: &str = "133456789ABCDEF0133456789ABCDEF0133456789ABCDEF0133456789ABCDEF0";
const FINAL_ZERO: &str = "WRECKSHOP_PRESENTMON_FINAL_V1 eventsLost=0 buffersLost=0 overflowedPresents=0\n";

fn seal_bytes(path: &Path, text: &str) -> Result<Value> {
    #[cfg(windows)]
    {
        use std::os::windows::ffi::OsStrExt;
        ensure!(path.as_os_str().encode_wide().count() < 260, "Cadence fixture path exceeds limit");
    }
    use std::io::Write;
    fs::File::create_new(path)?.write_all(text.as_bytes())?;
    Ok(json!({"path":path,"sha256":strict::digest(text.as_bytes())}))
}

fn file_role(dir: &Path, role: &Role, csv_text: &str, marker: &str) -> Result<Value> {
    fs::create_dir(dir)?;
    let seal = |name: &str, text: &str| seal_bytes(&dir.join(name), text);
    let csv_path = dir.join("frame.csv");
    let csv = seal_bytes(&csv_path, csv_text)?;
    let stdout = seal("tool.out", &format!("{HEALTHY}{marker}"))?;
    let stderr = seal("tool.err", &role.stderr.text)?;
    let mut argv = role.argv.clone();
    argv[3] = csv_path.to_str().context("Synthetic path is not UTF-8")?.to_owned();
    let terminal = seal("tool.json", &json!({
        "exitCode":0, "streamsDrained":true, "stopped":null, "argv":argv,
        "sessionName":role.name, "csvSha256":csv["sha256"], "fileSha256":FILE_LOCAL,
        "stdoutSha256":stdout["sha256"], "stderrSha256":stderr["sha256"],
    }).to_string())?;
    let mut coverage = strict::parse(&role.coverage.text)?;
    coverage["terminalSha256"] = terminal["sha256"].clone();
    coverage["csvSha256"] = csv["sha256"].clone();
    let coverage = seal("cover.json", &coverage.to_string())?;
    let id = json!({"pid":role.pid.get(),"capture":role.capture,"birthFiletime":100,"exitFiletime":200});
    Ok(json!({
        "role":role.name,"attempt":1,"incarnation":id,"tracerIncarnation":id,
        "pf1TraceSha256":role.trace,"baselineEpoch":1,"verifiedSwapchain":role.chain,
        "surfaceReceipt":seal("surface.json",&role.surface.text)?,
        "running":seal("running.json",&role.running.text)?,
        "nativeExit":seal("exit.json",&role.exit.text)?,
        "clientTerminal":seal("client.json",&role.client_terminal.text)?,
        "clientStdout":seal("client.out",&role.client_out.text)?,
        "clientStderr":seal("client.err",&role.client_err.text)?,
        "sessionName":role.name,"argv":argv,
        "captureFirstQpc":150_000_000_u64,"captureLastQpc":role.last_qpc,
        "coverageReceipt":coverage,"csv":csv,"terminal":terminal,"stdout":stdout,"stderr":stderr,
    }))
}

fn ratio_csv(role: &Role, late: u64) -> Result<String> {
    use std::fmt::Write;
    let header = role.csv.text.lines().next().context("Missing fixture CSV header")?;
    let mut csv = format!("{header}\n");
    let mut qpc = 151_000_000_u64;
    let pid = role.pid.get();
    let chain = role.chain;
    // A left witness, 2,000 measured completions and a right witness.
    // The compensating short interval preserves the same far edge.
    for index in 0..=2001 {
        if index > 0 {
            qpc += if index <= late { 399_000 }
                else if late == 21 && index == 22 { 199_000 }
                else { 299_000 };
        }
        writeln!(csv, "fixture.exe,{pid},0x{chain:X},DXGI,1,0,0,Composed: Flip,{qpc},20,1,1,1,1,NA,NA,NA")?;
    }
    Ok(csv)
}

fn file_reader_controls(run: &Path, source: &Bytes, a: &Role, b: &Role,
                        short: &Role, no_right: &Role) -> Result<Value> {
    let root = run.join("fc");
    fs::create_dir(&root)?;
    let source_ref = seal_bytes(&root.join("source.json"), &source.text)?;
    let shared = strict::parse(&source.text)?;
    let original_a = file_role(&root.join("a"), a, &a.csv.text, FINAL_ZERO)?;
    let original_b = file_role(&root.join("b"), b, &b.csv.text, FINAL_ZERO)?;
    let args = |other: &Value| json!({
        "schemaVersion":1,"scope":"steady-os-cadence-input","runDirectory":run,
        "sourceReceipt":source_ref,"launcherResultSha256":shared["launcherResultSha256"],
        "hostTraceSha256":shared["hostTraceSha256"],"bootQpcId":BOOT,"qpcHz":HZ,
        "openingTick":901,"displayHz":144,"reviewedLocalSha256":FILE_LOCAL,"stockSha256":TOOL,
        "a":original_a,"b":other,
    });
    let read = |name: &str, other: &Value, b_verdict: &str| -> Result<Value> {
        let content = args(other).to_string();
        let binding = root.join(format!("{name}.json"));
        let report = root.join(format!("{name}.out"));
        let pin = seal_bytes(&binding, &content)?;
        let digest = strict::text(&pin, "sha256")?;
        crate::timing::cadence::write_report(&binding, digest, &report)?;
        let verdict = strict::file(&report)?;
        ensure!(verdict["bindingSha256"] == digest
            && verdict["clients"][0]["role"] == "A" && verdict["clients"][0]["verdict"] == "Pass"
            && verdict["clients"][1]["role"] == "B" && verdict["clients"][1]["verdict"] == b_verdict,
            "Cadence file verdict differs: {verdict}");
        Ok(verdict)
    };
    let pair = read("pair", &original_b, "Fail")?;
    for (index, original) in [&original_a, &original_b].into_iter().enumerate() {
        let account = &pair["clients"][index]["finalAccounting"];
        let receipt = &account["receipt"];
        let embedded = strict::text(account, "receiptUtf8")?;
        ensure!(strict::parse(embedded)? == *receipt
            && receipt["terminalLossAccounted"] == true
            && receipt["terminalSha256"] == original["terminal"]["sha256"]
            && receipt["stdoutSha256"] == original["stdout"]["sha256"]
            && receipt["stderrSha256"] == original["stderr"]["sha256"]
            && account["sha256"] == strict::digest(embedded.as_bytes())
            && account["sha256"] == pair["clients"][index]["terminalLossReceiptSha256"]
            && account["sha256"] != original["terminal"]["sha256"]
            && account.get("path").is_none(),
            "Derived final accounting was crossed");
    }
    let missing = read("absent", &Value::Null, "Unavailable")?;
    ensure!(missing["clients"][1]["reason"] == "Original role capture or terminal unavailable",
        "Missing role received an unrelated verdict");
    let no_marker = file_role(&root.join("nm"), b, &b.csv.text, "")?;
    let partial = read("partial", &no_marker, "Unavailable")?;
    ensure!(partial["clients"][1]["reason"] == "Terminal ETW loss was not independently accounted"
        && partial["clients"][1].get("finalAccounting").is_none(), "Sampled zeros gained final credit");
    let loss = file_role(&root.join("lo"), b, &b.csv.text,
        &FINAL_ZERO.replace("buffersLost=0", "buffersLost=1"))?;
    let refused = read("loss", &loss, "Refused")?;
    ensure!(strict::text(&refused["clients"][1], "reason")?.contains("final accounting reported loss"),
        "Positive final loss refused for an unrelated reason");
    let mut crossed = original_b.clone();
    crossed["terminal"]["sha256"] = original_a["terminal"]["sha256"].clone();
    let wrong = read("cross", &crossed, "Refused")?;
    ensure!(strict::text(&wrong["clients"][1], "reason")?.contains("Evidence SHA-256 differs"),
        "Crossed terminal digest refused for an unrelated reason");
    let edge = file_role(&root.join("ce"), short, &short.csv.text, FINAL_ZERO)?;
    let edge_result = read("outer", &edge, "Unavailable")?;
    ensure!(edge_result["clients"][1]["reason"] == "Closed tracer coverage misses a window edge",
        "Outer capture edge refused for an unrelated reason");
    let inner = file_role(&root.join("de"), no_right, &no_right.csv.text, FINAL_ZERO)?;
    let inner_result = read("displayed", &inner, "Unavailable")?;
    ensure!(inner_result["clients"][1]["reason"] == "The 60-second presentation window lacks displayed coverage."
        && inner_result["clients"][1]["outerCoverage"]["coversWindow"] == true,
        "Displayed edge refused for an unrelated reason");

    for (case, late, verdict) in [("equal", 20, "Pass"), ("below", 21, "Fail")] {
        let threshold = file_role(&root.join(case), b, &ratio_csv(b, late)?, FINAL_ZERO)?;
        let grade = read(&format!("{case}-rate"), &threshold, verdict)?;
        ensure!(grade["clients"][1]["samples"] == 2000 && grade["clients"][1]["onTime"] == 2000 - late,
            "Exact 99-percent threshold denominator or numerator differs");
    }

    let refuse_pair = |name: &str, other: &Value, reason: &str| -> Result<()> {
        let binding = root.join(format!("{name}.json"));
        let report = root.join(format!("{name}.out"));
        let pin = seal_bytes(&binding, &args(other).to_string())?;
        let error = crate::timing::cadence::write_report(&binding, strict::text(&pin, "sha256")?, &report)
            .err().context("Conflicting pair accepted")?;
        ensure!(error.to_string().contains(reason) && !report.exists(),
            "Wrong pair-refusal reason or report published: {error:#}");
        Ok(())
    };
    let mut reused = original_b.clone();
    reused["csv"] = original_a["csv"].clone();
    refuse_pair("reuse", &reused, "A recorder output has more than one binding")?;
    let mut session = original_b.clone();
    session["sessionName"] = json!("a");
    refuse_pair("session", &session, "A and B reuse a role identity or recorder session")?;
    let report = root.join("pair.out");
    let binding = root.join("pair.json");
    let saved = fs::read(&report)?;
    let pin = strict::digest(&fs::read(&binding)?);
    let error = crate::timing::cadence::write_report(&binding, &pin, &report).err()
        .context("Occupied cadence report overwritten")?;
    ensure!(error.downcast_ref::<std::io::Error>().is_some_and(|io| io.kind() == std::io::ErrorKind::AlreadyExists)
        && fs::read(&report)? == saved, "Wrong occupied output failure or original changed");
    let fresh = root.join("wrong.out");
    let error = crate::timing::cadence::write_report(&binding, &"0".repeat(64), &fresh).err()
        .context("Unpinned binding accepted")?;
    ensure!(error.to_string().contains("Evidence SHA-256 differs") && !fresh.exists(),
        "Wrong binding digest produced or touched a report");
    Ok(json!({"syntheticOnly":true,"filePair":true,"missingAndUnqualified":true,
        "positiveLossRefused":true,"crossedDigestRefused":true,"bindingDigestRefused":true,
        "threshold":true,"outerAndDisplayedEdges":true,"sharedConflictsRefused":true,"occupiedReportPreserved":true}))
}
pub(super) fn exercise(original: &Path, work: &Path) -> Result<Value> {
    const INPUTS: [&str; 10] = [
        "Host.trace.jsonl", "A.trace.jsonl", "B.trace.jsonl", "A.script", "B.script",
        "materialized-plan.json", "daybreak-collection.json", "logs/steady-result.json",
        "launcher.json", "result.json",
    ];
    let work = fs::canonicalize(work)?;
    let run = work.join("p");
    #[cfg(windows)]
    {
        use std::os::windows::ffi::OsStrExt;
        for leaf in INPUTS.into_iter().chain(["pair-result.json", "local-marker-control-terminal"]) {
            ensure!(run.join(leaf).as_os_str().encode_wide().count() < 260,
                "Paired fixture path exceeds 260 UTF-16 units including NUL");
        }
    }
    fs::create_dir(&run)?;
    let result = (|| {
        fs::create_dir(run.join("logs"))?;
        for leaf in INPUTS {
            fs::copy(original.join(leaf), run.join(leaf))?;
        }
        exercise_copy(&run)
    })();
    let receipt = match &result {
        Ok(value) => json!({"syntheticOnly":true,"result":"pass","evidence":value}),
        Err(error) => json!({"syntheticOnly":true,"result":"fail","reason":format!("{error:#}")}),
    };
    if let Err(write_error) = write_json(&run.join("pair-result.json"), &receipt) {
        let context = format!("Could not retain the isolated paired fixture result: {write_error:#}");
        return match result {
            Ok(_) => Err(write_error.context(context)),
            Err(error) => Err(error.context(context)),
        };
    }
    result
}

fn exercise_copy(run: &Path) -> Result<Value> {
    let plan_path = run.join("materialized-plan.json");
    let steady_path = run.join("logs/steady-result.json");
    let mut plan = strict::parse(&fs::read_to_string(&plan_path)?)?;
    plan["Scripts"]["A:1"]["Path"] = json!(run.join("A.script"));
    plan["Scripts"]["B:1"]["Path"] = json!(run.join("B.script"));
    let plan_pin = write_json(&plan_path, &plan)?;
    let mut steady = strict::parse(&fs::read_to_string(&steady_path)?)?;
    steady["planSha256"] = json!(plan_pin);
    let steady_pin = write_json(&steady_path, &steady)?;
    let a = Role::new(run, "A", 101, 200_000, 3002, 62, 755_000_000)?;
    let b = Role::new(run, "B", 202, 1_100_000, 546, 63, 755_000_000)?;
    let launcher_path = run.join("launcher.json");
    let result_path = run.join("result.json");
    let mut launcher = strict::parse(&fs::read_to_string(&launcher_path)?)?;
    launcher["logSha256"]["steady-result.json"] = json!(steady_pin);
    launcher["processes"] = json!([a.launch,b.launch]);
    let launcher_pin = write_json(&launcher_path, &launcher)?;
    let mut result = strict::parse(&fs::read_to_string(&result_path)?)?;
    result["launcherSha256"] = json!(launcher_pin);
    let result_pin = write_json(&result_path, &result)?;
    let host_pin = strict::digest(&fs::read(run.join("Host.trace.jsonl"))?);
    let source = Bytes::record(run, "source.json", json!({"runId":11,"sessionId":22,
        "bootQpcId":BOOT,"qpcHz":HZ,"displayHz":144,"firstTick":901,"launcherResultSha256":result_pin,
        "hostTraceSha256":host_pin,"reference":{"startNs":START,"durationNs":SPAN,
        "measuredRefreshMilliHz":143980,"hostHz":60,"hostTicks":3600,"focusedRole":"A","ordinaryFrozenBuild":true,
        "workloadVerified":true,"authorityCohortVerified":true}}));
    let common = Common { source_receipt:source.artifact(),launcher_sha256:&result_pin,host_trace_sha256:&host_pin,
        boot_qpc_id:BOOT,tool_sha256:TOOL,qpc_hz:HZ,opening_tick:901,display_hz:144 };
    let a_args: Vec<_> = a.argv.iter().map(String::as_str).collect();
    let b_args: Vec<_> = b.argv.iter().map(String::as_str).collect();
    let local_final = local_marker_controls(run, &b, &b_args)?;
    let sampled = |role: &Role| -> Result<Bytes> {
        let receipt = sampled_utf8(&role.terminal,role.stdout.text.as_bytes(),role.stderr.text.as_bytes())?;
        ensure!(receipt["report"]["terminalLossAccounted"] == false,"Sampling credited final accounting");
        Ok(Bytes::record(run, &format!("{}-sampled.json",role.name),receipt))
    };
    let sampled_a = sampled(&a)?;
    let sampled_b = sampled(&b)?;
    let a_bound = a.role(&a_args,Some(&sampled_a),true);
    let check = |other: &RoleCapture<'_>, verdict: &str| -> Result<Value> {
        let report = read_pair(run,&common,Some(&a_bound),Some(other))?;
        ensure!(report["clients"][0]["verdict"] == "Pass" && report["clients"][1]["verdict"] == verdict
            && report["measuredRefreshMilliHz"] == 143980 && report["inputToVisible"] == "Unavailable",
            "Synthetic paired outcome differs: {report}");
        Ok(report)
    };
    let graded = check(&b.role(&b_args,None,true),"Fail")?;
    ensure!(graded["clients"][1]["observedSyncIntervals"] == json!([1,2]),"Mixed sync evidence was lost");
    let pending = check(&b.role(&b_args,Some(&sampled_b),false),"Unavailable")?;
    ensure!(pending["clients"][1]["reason"] == "Terminal ETW loss was not independently accounted",
        "Sampled-only control failed for an unrelated reason");
    let crossed = check(&b.role(&b_args,Some(&sampled_a),true),"Refused")?;
    ensure!(crossed["clients"][1]["reason"] == "Sampled health belongs to another tracer terminal",
        "Crossed health control failed for an unrelated reason");
    // Use the same original synthetic client identity and end just inside the window.
    let short = Role::new(run, "B", 202, 1_100_000, 545, 63, 751_000_000)?;
    let short_args: Vec<_> = short.argv.iter().map(String::as_str).collect();
    let outer = check(&short.role(&short_args,None,true),"Unavailable")?;
    ensure!(outer["clients"][1]["reason"] == "Closed tracer coverage misses a window edge",
        "Outer coverage failed for an unrelated reason");
    let no_right = Role::new(run, "B", 202, 1_100_000, 545, 63, 755_000_000)?;
    let no_right_args: Vec<_> = no_right.argv.iter().map(String::as_str).collect();
    let inner = check(&no_right.role(&no_right_args,None,true),"Unavailable")?;
    ensure!(inner["clients"][1]["reason"] == "The 60-second presentation window lacks displayed coverage."
        && inner["clients"][1]["outerCoverage"]["coversWindow"] == true,
        "Displayed coverage failed for an unrelated reason");
    let cadence_files = file_reader_controls(run, &source, &a, &b, &short, &no_right)?;
    let lost = HEALTHY.replace("EventsLost=0","EventsLost=1");
    let mut terminal = strict::parse(&b.terminal.text)?;
    terminal["stdoutSha256"] = json!(strict::digest(lost.as_bytes()));
    let altered = Bytes::record(run,"lost.json",terminal);
    let error = sampled_utf8(&altered,lost.as_bytes(),b"").err().context("Sampled loss accepted")?;
    ensure!(error.to_string().contains("reported ETW loss or overflow"),"Unexpected sampled loss refusal: {error:#}");
    let error = sampled_utf8(&b.terminal,&[0xFF,0xFE,0x41,0],b"").err().context("Wrong transport accepted")?;
    ensure!(error.to_string() == "Paired fixture requires original UTF-8 stdout","Unexpected transport refusal: {error:#}");
    Ok(json!({"syntheticOnly":true,"passFail":true,"sampledOnlyUnavailable":true,
        "crossedHealthRefused":true,"positiveSampledLossRefused":true,"nonUtf8Refused":true,
        "outerCoverageUnavailable":true,"displayedCoverageUnavailable":true,"localFinalMarker":local_final,"cadenceFiles":cadence_files}))
}
