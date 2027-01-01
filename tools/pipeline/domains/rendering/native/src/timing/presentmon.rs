//! Per-PID PresentMon 2.6.1 unified v2 CSV, with QPC and display tracking.
//! Process lifetime, primary surface and ETW loss evidence belong to the caller.
use anyhow::{Context, Result, ensure};

const HEADER: &str = concat!(
    "Application,ProcessID,SwapChainAddress,PresentRuntime,SyncInterval,PresentFlags,",
    "AllowsTearing,PresentMode,CPUStartQPC,FrameTime,CPUBusy,CPUWait,DisplayLatency,",
    "DisplayedTime,AnimationError,AnimationTime,MsFlipDelay",
);

#[derive(Debug, PartialEq, Eq)]
pub(crate) struct Sample<'a> {
    pub cpu_qpc: u64,
    pub present_mode: &'a str,
    pub sync_interval: i32,
    pub latency_ns: Option<u64>,
    pub displayed_ns: Option<u64>,
}

// Convert the serialized decimal, preserving its quantization. The interval
// analyser accounts for v2.6.1's rounding to 0.0001 ms separately.
fn display_ns(raw: &str) -> Result<u64> {
    let (whole, fraction) = raw.split_once('.').unwrap_or((raw, ""));
    ensure!(
        !whole.is_empty()
            && whole.bytes().all(|byte| byte.is_ascii_digit())
            && fraction.bytes().all(|byte| byte.is_ascii_digit())
            && (!raw.contains('.') || !fraction.is_empty()),
        "Expected a nonnegative decimal display metric"
    );
    let fraction = fraction.trim_end_matches('0');
    ensure!(fraction.len() <= 6, "Display metric is finer than one nanosecond");
    let ns = if fraction.is_empty() {
        0
    } else {
        fraction.parse::<u64>()? * 10_u64.pow(6 - fraction.len() as u32)
    };
    whole
        .parse::<u64>()?
        .checked_mul(1_000_000)
        .and_then(|ms| ms.checked_add(ns))
        .context("Display metric exceeds u64 nanoseconds")
}

pub(crate) fn read(csv: &str, pid: u32) -> Result<Vec<Sample<'_>>> {
    ensure!(pid != 0, "Expected a nonzero target PID");
    let mut lines = csv.strip_prefix('\u{feff}').unwrap_or(csv).lines();
    ensure!(
        lines.next() == Some(HEADER),
        "Unexpected PresentMon unified v2 QPC CSV header"
    );

    let mut identity = None;
    let mut previous = 0;
    let mut samples = Vec::new();
    for (index, line) in lines.enumerate() {
        let sample = (|| -> Result<Sample<'_>> {
            let fields: Vec<_> = line.split(',').collect();
            let [app, process, address, runtime, sync, flags, tearing, mode, qpc, frame,
                busy, wait, latency, displayed, animation_error, animation_time, flip_delay] =
                *fields.as_slice()
            else {
                anyhow::bail!("Expected 17 PresentMon CSV fields");
            };
            ensure!(
                !app.trim().is_empty() && !app.contains('"') && !app.chars().any(char::is_control),
                "Invalid PresentMon application field"
            );
            // The unified writer formats the PID and flags with signed %d.
            let recorded_pid = process
                .parse::<u32>()
                .or_else(|_| process.parse::<i32>().map(|bits| bits as u32))
                .context("Invalid PresentMon PID")?;
            ensure!(recorded_pid == pid, "PresentMon row names a different PID");
            let address = address
                .strip_prefix("0x")
                .or_else(|| address.strip_prefix("0X"))
                .filter(|hex| hex.bytes().all(|byte| byte.is_ascii_hexdigit()))
                .context("Invalid PresentMon swapchain address")?;
            let chain = u64::from_str_radix(address, 16).context("Invalid PresentMon swapchain address")?;
            ensure!(chain != 0, "Missing PresentMon swapchain address");
            // Other is the writer's fallback runtime, including non-DXGI paths.
            // A uniform runtime label never establishes the application's backend.
            ensure!(matches!(runtime, "DXGI" | "D3D9" | "Other"), "Invalid PresentMon runtime");
            ensure!(
                matches!(mode,
                    "Hardware: Legacy Flip" | "Hardware: Legacy Copy to front buffer"
                    | "Hardware: Independent Flip" | "Composed: Flip"
                    | "Composed: Copy with GPU GDI" | "Composed: Copy with CPU GDI"
                    | "Hardware Composed: Independent Flip"),
                "Unknown or ambiguous PresentMon present mode"
            );
            if let Some((original_app, original_chain, original_runtime, original_mode)) = identity {
                ensure!(
                    app == original_app && (chain, runtime, mode) == (original_chain, original_runtime, original_mode),
                    "Mixed PresentMon application, swapchain, runtime or present mode"
                );
            } else {
                identity = Some((app, chain, runtime, mode));
            }

            let sync_interval = sync.parse::<i32>().context("Invalid PresentMon sync interval")?;
            flags.parse::<i32>().map(|_| ()).or_else(|_| flags.parse::<u32>().map(|_| ()))
                .context("Invalid PresentMon present flags")?;
            ensure!(matches!(tearing, "0" | "1"), "Invalid PresentMon AllowsTearing");
            ensure!(qpc.bytes().all(|byte| byte.is_ascii_digit()), "Invalid PresentMon QPC");
            let cpu_qpc = qpc.parse::<u64>().context("Invalid PresentMon QPC")?;
            ensure!(cpu_qpc > previous, "PresentMon CPU QPC is zero, repeated or out of order");
            previous = cpu_qpc;

            for (name, raw) in [("FrameTime", frame), ("CPUBusy", busy), ("CPUWait", wait)] {
                let value = raw.parse::<f64>().with_context(|| format!("Invalid PresentMon {name}"))?;
                ensure!(value.is_finite() && value >= 0.0, "Invalid PresentMon {name}");
            }
            for (name, raw) in [
                ("AnimationError", animation_error), ("AnimationTime", animation_time), ("MsFlipDelay", flip_delay),
            ] {
                if raw != "NA" {
                    let value = raw.parse::<f64>().with_context(|| format!("Invalid PresentMon {name}"))?;
                    ensure!(value.is_finite(), "Invalid PresentMon {name}");
                }
            }

            let (latency_ns, displayed_ns) = match (latency, displayed) {
                ("NA", "NA") => (None, None),
                ("NA", _) | (_, "NA") => anyhow::bail!("PresentMon display metrics disagree on availability"),
                _ => {
                    let latency = display_ns(latency).context("Invalid PresentMon DisplayLatency")?;
                    let duration = display_ns(displayed).context("Invalid PresentMon DisplayedTime")?;
                    ensure!(duration > 0, "PresentMon displayed duration must be positive");
                    (Some(latency), Some(duration))
                }
            };
            Ok(Sample { cpu_qpc, present_mode: mode, sync_interval, latency_ns, displayed_ns })
        })()
        .with_context(|| format!("PresentMon CSV line {}", index + 2))?;
        samples.push(sample);
    }
    Ok(samples)
}
