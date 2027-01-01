//! Partial OS-reported presentation cadence for one client.
//! The caller owns capture identity, same-clock qualification and lossless closure.

use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};

use super::presentmon::read;

const NS_PER_SECOND: i128 = 1_000_000_000;
const WINDOW_NS: u64 = 60_000_000_000;
const MAX_GAP_NS: i128 = 100_000_000;
// DisplayLatency is printed to four decimal places in milliseconds.
const HALF_PRINT_STEP_NS: u64 = 50;

#[derive(Clone, Copy)]
struct Bounds {
    lo: i128,
    hi: i128,
}

impl Bounds {
    fn since(self, earlier: Self) -> Result<Self> {
        Ok(Self {
            lo: self.lo.checked_sub(earlier.hi).context("Presentation lower bound overflow.")?,
            hi: self.hi.checked_sub(earlier.lo).context("Presentation upper bound overflow.")?,
        })
    }

    fn report_ns(self, hz: i128) -> Result<Value> {
        let lower = u64::try_from(self.lo / hz)?;
        let upper = u64::try_from(self.hi / hz + (self.hi % hz != 0) as i128)?;
        Ok(json!({"lower": lower, "upper": upper}))
    }
}

#[derive(Clone, Copy)]
struct Present {
    cpu_qpc: u64,
    time: Bounds,
}

fn unavailable(reason: &str) -> Value {
    json!({"verdict": "Unavailable", "reason": reason})
}

pub(crate) fn analyse(
    csv: &str,
    pid: u32,
    origin_qpc: u64,
    origin_gap: u64,
    hz: u64,
    start_ns: u64,
) -> Result<Value> {
    ensure!(pid != 0, "Invalid presentation process identity.");
    let samples = read(csv, pid)?;
    ensure!(hz <= i64::MAX as u64, "Invalid Windows QPC frequency.");
    if hz == 0 {
        return Ok(unavailable("Windows QPC frequency is missing."));
    }
    origin_qpc.checked_add(origin_gap).context("Host QPC origin bracket overflow.")?;
    let end_ns = start_ns.checked_add(WINDOW_NS).context("Presentation window overflow.")?;
    let hz = i128::from(hz);

    // Keep exact rational coordinates in units of nanoseconds times frequency.
    // Express the uncertain window on the raw origin clock so origin uncertainty
    // cancels from event-to-event distances.
    let origin_width = i128::from(origin_gap) * NS_PER_SECOND;
    let window_edge = |ns: u64| -> Result<Bounds> {
        let lo = i128::from(ns) * hz;
        let hi = lo.checked_add(origin_width).context("Presentation window bound overflow.")?;
        Ok(Bounds { lo, hi })
    };
    let start = window_edge(start_ns)?;
    let end = window_edge(end_ns)?;

    // Retain the last event at/before opening, all events in (start, end],
    // and a strict post-window witness. Check even the redundant suffix for
    // ambiguous membership or re-entry.
    let mut left = None;
    let mut measured = Vec::new();
    let mut right = None;
    let mut previous = None::<Present>;
    for sample in samples {
        let latency = match (sample.latency_ns, sample.displayed_ns) {
            (Some(latency), Some(_)) => latency,
            (None, None) => continue,
            _ => anyhow::bail!("Inconsistent displayed presentation row."),
        };
        let raw = (i128::from(sample.cpu_qpc) - i128::from(origin_qpc)) * NS_PER_SECOND;
        // One counter tick each way covers cross-thread QPC ordering ambiguity.
        let lo = (raw - NS_PER_SECOND)
            .checked_add(i128::from(latency.saturating_sub(HALF_PRINT_STEP_NS)) * hz)
            .context("Presentation lower timestamp overflow.")?;
        let upper_latency = (i128::from(latency) + i128::from(HALF_PRINT_STEP_NS))
            .checked_mul(hz)
            .context("Presentation upper timestamp overflow.")?;
        let hi = (raw + NS_PER_SECOND)
            .checked_add(upper_latency)
            .context("Presentation upper timestamp overflow.")?;
        let present = Present { cpu_qpc: sample.cpu_qpc, time: Bounds { lo, hi } };
        if lo > end.hi {
            if right.is_none() {
                right = Some(present);
            }
            continue;
        }

        let before = hi <= start.lo;
        let inside = lo > start.hi && hi <= end.lo;
        if !before && !inside {
            return Ok(unavailable("A displayed event can cross a window boundary."));
        }
        ensure!(right.is_none() && (!before || measured.is_empty()),
            "Displayed events re-enter an earlier window partition.");
        if let Some(prior) = previous {
            let distance = present.time.since(prior.time)?;
            ensure!(distance.hi > 0, "Displayed events collapse or reverse order.");
            if distance.lo <= 0 {
                return Ok(unavailable("Strict displayed-event order is ambiguous."));
            }
        }
        previous = Some(present);
        if before {
            left = Some(present);
        } else {
            measured.push(present);
        }
    }

    let (Some(left), Some(right)) = (left, right) else {
        return Ok(unavailable("The 60-second presentation window lacks displayed coverage."));
    };
    let (Some(first), Some(last)) = (measured.first(), measured.last()) else {
        return Ok(json!({
            "verdict": "Fail",
            "samples": 0,
            "onTime": 0,
            "possiblyOnTime": 0,
            "worstNs": WINDOW_NS,
            "worstLowerNs": WINDOW_NS,
            "statisticsNs": null,
            "openingEdgeNs": null,
            "closingEdgeNs": null,
            "deadlineMisses": [],
            "stalls": [{
                "kind": "emptyWindow",
                "fromCpuQpc": left.cpu_qpc,
                "throughCpuQpc": right.cpu_qpc,
                "gapNs": {"lower": WINDOW_NS, "upper": WINDOW_NS},
                "certain": true
            }],
            "reason": "The covered window has no displayed events."
        }));
    };

    let deadline = NS_PER_SECOND * hz / 30;
    let max_gap = MAX_GAP_NS * hz;
    let mut worst = Bounds { lo: 0, hi: 0 };
    let mut miss_evidence = Vec::new();
    let mut stall_evidence = Vec::new();
    let mut observe_gap = |gap: Bounds, kind: &str, from: u64, through: u64| -> Result<()> {
        worst.lo = worst.lo.max(gap.lo);
        worst.hi = worst.hi.max(gap.hi);
        if gap.hi > max_gap {
            stall_evidence.push(json!({
                "kind": kind, "fromCpuQpc": from, "throughCpuQpc": through,
                "gapNs": gap.report_ns(hz)?, "certain": gap.lo > max_gap
            }));
        }
        Ok(())
    };
    let opening = first.time.since(start)?;
    let closing = end.since(last.time)?;
    observe_gap(opening, "openingEdge", left.cpu_qpc, first.cpu_qpc)?;
    observe_gap(closing, "closingEdge", last.cpu_qpc, right.cpu_qpc)?;

    let mut intervals = Vec::with_capacity(measured.len());
    let mut on_time = 0;
    let mut possibly_on_time = 0;
    let mut previous = left;
    for present in &measured {
        let gap = present.time.since(previous.time)?;
        on_time += (gap.hi <= deadline) as usize;
        possibly_on_time += (gap.lo <= deadline) as usize;
        if gap.hi > deadline {
            miss_evidence.push(json!({
                "fromCpuQpc": previous.cpu_qpc, "throughCpuQpc": present.cpu_qpc,
                "intervalNs": gap.report_ns(hz)?, "certain": gap.lo > deadline
            }));
        }
        observe_gap(gap, "completedInterval", previous.cpu_qpc, present.cpu_qpc)?;
        intervals.push(gap);
        previous = *present;
    }

    let count = intervals.len() as u128;
    let verdict = if worst.lo > max_gap || (possibly_on_time as u128) * 100 < count * 99 {
        "Fail"
    } else if worst.hi <= max_gap && (on_time as u128) * 100 >= count * 99 {
        "Pass"
    } else {
        "Unavailable"
    };

    let mut lower: Vec<_> = intervals.iter().map(|gap| gap.lo).collect();
    let mut upper: Vec<_> = intervals.iter().map(|gap| gap.hi).collect();
    lower.sort_unstable();
    upper.sort_unstable();
    let rank = |per_mille: u128| -> Result<Value> {
        let index = ((count * per_mille - 1) / 1000) as usize;
        Bounds { lo: lower[index], hi: upper[index] }.report_ns(hz)
    };
    let worst_ns = worst.report_ns(hz)?;
    Ok(json!({
        "verdict": verdict,
        "samples": intervals.len(),
        "onTime": on_time,
        "possiblyOnTime": possibly_on_time,
        "worstNs": worst_ns["upper"],
        "worstLowerNs": worst_ns["lower"],
        "statisticsNs": {"median": rank(500)?, "p95": rank(950)?, "p99": rank(990)?, "p999": rank(999)?},
        "openingEdgeNs": opening.report_ns(hz)?,
        "closingEdgeNs": closing.report_ns(hz)?,
        "deadlineMisses": miss_evidence,
        "stalls": stall_evidence,
        "reason": (verdict == "Unavailable").then_some("Timing bounds straddle a grading limit.")
    }))
}
