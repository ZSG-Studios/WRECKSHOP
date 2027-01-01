//! Offline producer for the paired reader's sampled-health diagnostic.
//! The caller independently binds the normalized terminal to the original
//! role, verified binary, session and exact argv.

use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};
use std::borrow::Cow;

fn decode_console(bytes: &[u8]) -> Result<Cow<'_, str>> {
    if let Some(utf16) = bytes.strip_prefix(&[0xff, 0xfe]) {
        let words = utf16.chunks_exact(2);
        ensure!(words.remainder().is_empty(), "truncated UTF-16LE tool stream");
        let words: Vec<_> = words.map(|pair| u16::from_le_bytes([pair[0], pair[1]])).collect();
        return Ok(Cow::Owned(String::from_utf16(&words).context("invalid UTF-16LE tool stream")?));
    }
    let text = std::str::from_utf8(bytes).context("invalid UTF-8 tool stream")?;
    ensure!(!text.contains('\0'), "unexpected NUL in UTF-8 tool stream");
    Ok(Cow::Borrowed(text))
}

pub(crate) fn sampled_receipt(
    terminal_text: &str,
    stdout_bytes: &[u8],
    stderr_bytes: &[u8],
) -> Result<Value> {
    let terminal = crate::strict::parse(terminal_text)?;
    ensure!(
        terminal["streamsDrained"] == true && terminal.get("stopped").is_some_and(Value::is_null),
        "PresentMon original streams incomplete or stopped"
    );
    let exit = i32::try_from(terminal["exitCode"].as_i64().context("missing native exit")?)?;
    let stdout_sha = crate::strict::digest(stdout_bytes);
    let stderr_sha = crate::strict::digest(stderr_bytes);
    ensure!(
        crate::strict::text(&terminal, "stdoutSha256")?.eq_ignore_ascii_case(&stdout_sha)
            && crate::strict::text(&terminal, "stderrSha256")?.eq_ignore_ascii_case(&stderr_sha),
        "PresentMon original stream digest differs"
    );
    let report = super::presentmon_health::check(
        exit,
        &decode_console(stdout_bytes)?,
        &decode_console(stderr_bytes)?,
    )?;
    Ok(json!({
        "terminalSha256": crate::strict::digest(terminal_text.as_bytes()),
        "stdoutSha256": stdout_sha,
        "stderrSha256": stderr_sha,
        "report": report,
    }))
}

// The caller independently binds these approved executable digests and exact
// arguments to one original native lifetime. Stock and local pins are distinct.
pub(crate) struct LocalRecorder<'a> {
    pub reviewed_sha256: &'a str,
    pub stock_sha256: &'a str,
    pub native_pid: std::num::NonZeroU32,
    pub session_name: &'a str,
    pub argv: &'a [&'a str],
}

fn matches_pin(expected: &str, actual: &str) -> bool {
    expected.len() == 64 && expected.bytes().all(|byte| byte.is_ascii_hexdigit())
        && expected.eq_ignore_ascii_case(actual)
}

const MARKER: &str = "WRECKSHOP_PRESENTMON_FINAL_V1";

fn final_counter(field: &str, key: &str) -> Result<u64> {
    let digits = field.strip_prefix(key).context("Wrong final PresentMon counter")?;
    ensure!(!digits.is_empty() && digits.bytes().all(|byte| byte.is_ascii_digit())
        && (digits == "0" || !digits.starts_with('0')), "Noncanonical final PresentMon counter");
    digits.parse().context("Final PresentMon counter exceeds u64")
}

fn final_marker(stdout: &str) -> Result<Option<(&str, [u64; 3])>> {
    let mut offset = 0;
    let mut found = None;
    for record in stdout.split_inclusive('\n') {
        if record.contains("WRECKSHOP_PRESENTMON_") {
            ensure!(found.is_none(), "Duplicate final PresentMon marker");
            let line = record.strip_suffix('\n').context("Incomplete final PresentMon line")?;
            let line = line.strip_suffix('\r').unwrap_or(line);
            let mut fields = line.split(' ');
            ensure!(fields.next() == Some(MARKER), "Wrong final PresentMon marker");
            let events = final_counter(fields.next().context("Missing final events")?, "eventsLost=")?;
            let buffers = final_counter(fields.next().context("Missing final buffers")?, "buffersLost=")?;
            let overflow = final_counter(fields.next().context("Missing final overflow")?, "overflowedPresents=")?;
            ensure!(fields.next().is_none(), "Unexpected final PresentMon fields");
            found = Some((offset, [events, buffers, overflow]));
        } else if found.is_some() {
            ensure!(matches!(record, "\n" | "\r\n"), "Output follows final PresentMon marker");
        }
        offset += record.len();
    }
    Ok(found.map(|(at, counts)| (&stdout[..at], counts)))
}

/// Build the existing paired-reader loss record only from a bound local-tool
/// terminal and its full original streams and CSV. Absence remains unavailable.
pub(crate) fn local_final_receipt(
    binding: &LocalRecorder<'_>,
    terminal: &super::presentation_pair::Artifact<'_>,
    stdout: &super::presentation_pair::Artifact<'_>,
    stderr: &super::presentation_pair::Artifact<'_>,
    csv: &super::presentation_pair::Artifact<'_>,
) -> Result<Option<Value>> {
    ensure!(matches_pin(binding.stock_sha256, binding.stock_sha256)
        && !binding.stock_sha256.eq_ignore_ascii_case(binding.reviewed_sha256),
        "Local PresentMon image must differ from the stock pin");
    let artifacts = [terminal, stdout, stderr, csv];
    for (index, artifact) in artifacts.iter().enumerate() {
        ensure!(artifact.path.is_absolute()
            && !artifacts[..index].iter().any(|other| other.path == artifact.path)
            && matches_pin(artifact.sha256, &crate::strict::digest(artifact.text.as_bytes())),
            "PresentMon original artifact path or SHA-256 differs");
    }
    let record = crate::strict::parse(terminal.text)?;
    ensure!(record["exitCode"] == 0 && record["streamsDrained"] == true
        && record.get("stopped").is_some_and(Value::is_null),
        "PresentMon terminal not clean and drained");
    ensure!(matches_pin(binding.reviewed_sha256, crate::strict::text(&record, "fileSha256")?),
        "Terminal image differs from approved local PresentMon");
    let pid = binding.native_pid.to_string();
    let csv_path = csv.path.to_str().context("PresentMon CSV path is not UTF-8")?;
    let ["--process_id", target, "--output_file", output, "--qpc_time", "--v2_metrics",
        "--no_console_stats", "--no_track_input", "--no_track_gpu", "--track_etw_status",
        "--timed", seconds, "--terminate_after_timed", "--terminate_on_proc_exit",
        "--session_name", session] = binding.argv else {
        anyhow::bail!("Unexpected approved local PresentMon arguments");
    };
    let span: u32 = seconds.parse().context("Invalid PresentMon duration")?;
    ensure!(*target == pid.as_str() && *output == csv_path && *session == binding.session_name
        && !binding.session_name.is_empty() && span > 0 && *seconds == span.to_string().as_str()
        && record["sessionName"] == binding.session_name && record["argv"] == json!(binding.argv),
        "PresentMon PID, session, CSV path or terminal arguments differ");
    ensure!(matches_pin(csv.sha256, crate::strict::text(&record, "csvSha256")?)
        && matches_pin(stdout.sha256, crate::strict::text(&record, "stdoutSha256")?)
        && matches_pin(stderr.sha256, crate::strict::text(&record, "stderrSha256")?),
        "PresentMon terminal names different output bytes");
    ensure!(!stdout.text.contains('\0') && !stderr.text.contains('\0')
        && !stderr.text.contains("WRECKSHOP_PRESENTMON_"), "Invalid final PresentMon stream");
    let Some((sampled, [events, buffers, overflow])) = final_marker(stdout.text)? else {
        return Ok(None);
    };
    ensure!([events, buffers, overflow] == [0; 3], "PresentMon final accounting reported loss");
    // Check the original stock diagnostics ahead of the marker without changing
    // their reader or claiming that the marker-less prefix is the sealed stdout.
    super::presentmon_health::check(0, sampled, stderr.text)?;
    Ok(Some(json!({
        "terminalLossAccounted": true,
        "terminalSha256": terminal.sha256, "stdoutSha256": stdout.sha256, "stderrSha256": stderr.sha256,
        "eventsLost": events, "buffersLost": buffers, "overflowedPresents": overflow,
    })))
}
