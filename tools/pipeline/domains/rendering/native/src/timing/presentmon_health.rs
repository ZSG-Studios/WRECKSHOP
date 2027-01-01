//! Aggregate console evidence for the pinned PresentMon 2.6.1 paired mode.
//! The caller binds the exact CLI, native terminal, and complete drained streams.

use anyhow::{Context, Result, bail, ensure};
use serde_json::{Value, json};

const START: &str = "Started recording.";
const STOP: &str = "Stopped recording.";
const STATUS: &str = "[ETW Status] ";

// MainThread.cpp allows this warning when SeDebugPrivilege is unavailable.
// The paired mode selects a verified PID and independently binds its lifetime.
const PROCESS_QUERY_WARNING: [&str; 4] = [
    "warning: PresentMon requires elevated privilege in order to query processes that are",
    "short-running or started on another account.  Without it, those processes will",
    "be listed as '<unknown>' and they can't be targeted by --process_name nor trigger",
    "--terminate_on_proc_exit.",
];

fn lines(stream: &str) -> impl Iterator<Item = &str> {
    stream
        .strip_prefix('\u{feff}')
        .unwrap_or(stream)
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
}

fn check_stderr(stderr: &str) -> Result<bool> {
    let mut remaining = lines(stderr).peekable();
    if remaining.peek().copied() == Some(PROCESS_QUERY_WARNING[0]) {
        for expected in PROCESS_QUERY_WARNING {
            ensure!(
                remaining.next() == Some(expected),
                "malformed PresentMon process-query warning"
            );
        }
        ensure!(remaining.next().is_none(), "additional PresentMon stderr");
        return Ok(true);
    }
    if let Some(line) = remaining.next() {
        ensure!(
            ![" ETW buffers were lost.", " ETW events were lost.", " overflowed present events"]
                .iter()
                .any(|flag| line.contains(*flag)),
            "PresentMon reported ETW loss or overflow at shutdown"
        );
        bail!("unexpected PresentMon stderr");
    }
    Ok(false)
}

fn counter(field: &str, prefix: &str) -> Result<u32> {
    let value = field.strip_prefix(prefix).context("wrong PresentMon ETW field")?;
    ensure!(
        !value.is_empty() && value.bytes().all(|byte| byte.is_ascii_digit()),
        "malformed PresentMon ETW count"
    );
    value.parse().context("PresentMon ETW count exceeds u32")
}

fn status(sample: &str) -> Result<f64> {
    let fields: Vec<_> = sample.split_ascii_whitespace().collect();
    let [fill, in_use, total, events, buffers, overflow] = fields.as_slice() else {
        bail!("wrong PresentMon ETW status field count");
    };
    let fill = fill
        .strip_prefix("BufferFillPct=")
        .and_then(|value| value.strip_suffix('%'))
        .context("missing PresentMon ETW fill percentage")?;
    let (whole, fraction) = fill.split_once('.').context("invalid PresentMon ETW percentage")?;
    let tenths = counter(whole, "")? as f64 * 10.0 + counter(fraction, "")? as f64;
    let fill = tenths / 10.0;
    let in_use = counter(in_use, "BuffersInUse=")?;
    let total = counter(total, "TotalBuffers=")?;
    let events = counter(events, "EventsLost=")?;
    let buffers = counter(
        buffers.strip_suffix(',').context("missing PresentMon ETW separator")?,
        "BuffersLost=",
    )?;
    let overflow = counter(overflow, "OverflowedPresents=")?;
    ensure!(
        fraction.len() == 1 && total > 0 && in_use <= total && fill <= 100.0
            && (fill - (100.0 * f64::from(in_use) / f64::from(total))).abs() <= 0.050_001,
        "inconsistent PresentMon ETW buffer status"
    );
    ensure!(
        events == 0 && buffers == 0 && overflow == 0,
        "PresentMon reported ETW loss or overflow (events={events}, buffers={buffers}, presents={overflow})"
    );
    Ok(fill)
}

pub(crate) fn check(exit: i32, stdout: &str, stderr: &str) -> Result<Value> {
    ensure!(exit == 0, "PresentMon native exit {exit}");
    let process_query_warning = check_stderr(stderr)?;
    let mut started = false;
    let mut stopped = false;
    let mut samples = 0_u64;
    let mut recording_samples = 0_u64;
    let mut max_fill = 0.0_f64;
    for line in lines(stdout) {
        match line {
            START if !started => started = true,
            STOP if started && !stopped => stopped = true,
            _ => {
                let sample = line.strip_prefix(STATUS).context("unexpected PresentMon stdout")?;
                ensure!(started, "PresentMon ETW status before recording");
                max_fill = max_fill.max(status(sample)?);
                samples += 1;
                if !stopped {
                    recording_samples += 1;
                }
            }
        }
    }
    ensure!(started && stopped, "missing PresentMon recording boundary");
    ensure!(recording_samples > 0, "missing PresentMon ETW status during recording");

    // v2.6.1 prints only positive shutdown warnings. A clean transcript cannot
    // prove the final ETW query succeeded or supply exact terminal totals.
    Ok(json!({
        "scope": "session-wide",
        "statusSamples": samples,
        "recordingStatusSamples": recording_samples,
        "maxBufferFillPct": max_fill,
        "sampledEventsLost": 0,
        "sampledBuffersLost": 0,
        "sampledOverflowedPresents": 0,
        "shutdownWarningsPresent": false,
        "terminalLossAccounted": false,
        "processQueryWarning": process_query_warning,
    }))
}
