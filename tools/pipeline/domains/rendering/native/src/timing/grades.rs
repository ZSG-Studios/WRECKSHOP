//! Measurement aggregation is independent of the final timing grade.
use super::capture::{Window, number};
use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};

pub(super) const TARGET_LIMIT: u64 = 50_000_000;
pub(super) const MINIMUM_LIMIT: u64 = 100_000_000;

fn metric<'a>(row: &'a Value, name: &str) -> Result<Option<&'a Value>> {
    let field = &row[name];
    ensure!(field.as_object().is_some_and(|m| m.len() == 1), "Missing or malformed metric {name}.");
    if let Some(value) = field.get("value") { return Ok(Some(value)); }
    ensure!(matches!(field["unavailable"].as_str(),
        Some("notSampled" | "unsupported" | "notApplicable" | "pending" | "disabled")),
        "Unknown availability for {name}.");
    Ok(None)
}

fn duration(row: &Value, name: &str) -> Result<Option<u64>> {
    metric(row, name)?.map(|v| v.as_u64().with_context(|| format!("Expected an unsigned integer for {name}."))).transpose()
}

fn is_wire_u32(value: &Value) -> bool {
    value.as_u64().is_some_and(|n| u32::try_from(n).is_ok())
}

fn series(rows: &[Value], name: &str) -> Result<Value> {
    let mut values = Vec::with_capacity(rows.len());
    let mut counts = json!({});
    for row in rows {
        if let Some(value) = duration(row, name)? {
            values.push(value);
        } else {
            let reason = row[name]["unavailable"].as_str().context("Missing availability reason.")?;
            let count = counts[reason].as_u64().unwrap_or(0);
            counts[reason] = json!(count + 1);
        }
    }
    values.sort_unstable();
    let n = values.len();
    let stats = if n == 0 { Value::Null } else {
        let rank = |per_mille: usize| values[(n * per_mille - 1) / 1000];
        json!({"median":rank(500), "p95":rank(950), "p99":rank(990), "p999":rank(999), "worst":values[n-1]})
    };
    Ok(json!({"samples":n, "unavailable":counts, "statisticsNs":stats}))
}

pub(super) fn stalls(rows: &[Value], gaps: &[Value], start: u64, authority: bool) -> Result<Vec<Value>> {
    let end = start.saturating_add(60_000_000_000);
    let kind = if authority { "tick" } else { "frame" };
    let metrics: &[&str] = if authority { &["criticalWorkNs"] } else { &["appIntervalNs", "presentIntervalNs"] };
    let mut ledger = Vec::new();
    for (index, row) in rows.iter().enumerate() {
        let at = number(row, "elapsedNs")?;
        if index != 0 && at >= start {
            let previous = &rows[index - 1];
            let from = number(previous, "elapsedNs")?;
            if from <= end && at - from >= 1_000_000_000 {
                let first = number(previous, "sequence")?;
                let last = number(row, "sequence")?;
                if !gaps.iter().any(|gap| gap["firstSequence"].as_u64().is_some_and(|lost| first < lost && lost < last)) {
                    ledger.push(json!({"source":"publicationGap", "firstId":previous[kind], "lastId":row[kind],
                        "fromElapsedNs":from, "throughElapsedNs":at, "durationNs":at - from}));
                }
            }
        }
        if at > end { break; }
        if at >= start {
            for &name in metrics {
                if let Some(ns) = duration(row, name)?.filter(|&v| v >= 1_000_000_000) {
                    ledger.push(json!({"source":name, "id":row[kind], "publishedElapsedNs":at, "durationNs":ns}));
                }
            }
        }
    }
    Ok(ledger)
}

pub(crate) fn authority(w: &Window<'_>, out: &mut Value) -> Result<()> {
    let last = w.rows.last().context("Missing measured authority ticks.")?;
    let tail = (w.after["sequence"] != last["sequence"]).then_some(w.after);
    let mut previous = None::<(u64, u64)>;
    for row in std::iter::once(w.before).chain(w.rows).chain(tail) {
        let scheduled = number(row, "scheduled")?;
        let completed = number(row, "completed")?;
        let debt = number(row, "debt")?;
        ensure!(number(row, "tick")? == completed, "Authority tick identity differs from the committed count.");
        ensure!(scheduled.checked_sub(completed) == Some(debt)
            && !previous.is_some_and(|(s,c)| scheduled < s || c.checked_add(1) != Some(completed)),
            "Tick counters or debt do not reconcile.");
        previous = Some((scheduled, completed));
    }
    let elapsed = number(w.after, "elapsedNs")? - number(w.before, "elapsedNs")?;
    let delta = |row: &Value, field: &str| -> Result<u64> {
        Ok(number(row, field)? - number(w.before, field)?)
    };
    let scheduled = delta(w.after, "scheduled")?;
    let completed = delta(w.after, "completed")?;
    let measured_scheduled = delta(last, "scheduled")?;
    let measured_completed = delta(last, "completed")?;
    out["window"] = json!({
        "firstTick":w.before["tick"], "lastTick":w.after["tick"], "elapsedNs":elapsed,
        "scheduled":scheduled, "completed":completed, "openingDebt":w.before["debt"],
        "closingDebt":w.after["debt"], "completedHz":(completed as f64 * 1e9 / elapsed as f64),
        "measuredLastTick":last["tick"], "measuredScheduled":measured_scheduled,
        "measuredCompleted":measured_completed, "measuredClosingDebt":last["debt"]
    });
    ensure!(completed >= 3600 && w.before["debt"] == 0 && w.after["debt"] == 0 &&
        (scheduled as u128 * 1_000_000_000).abs_diff(elapsed as u128 * 60) <= 1_000_000_000,
        "60 Hz cadence or boundary debt gate failed.");
    ensure!(measured_scheduled == 3600 && measured_completed == 3600 && last["debt"] == 0,
        "The measured 60 seconds must contain 3600 scheduled and completed ticks with zero closing debt.");
    out["criticalWork"] = series(w.rows, "criticalWorkNs")?;
    if out["criticalWork"]["samples"] != w.rows.len() as u64 {
        out["reason"] = json!("Required critical-work samples are unavailable.");
    } else {
        out["verdict"] = json!("Ready");
    }
    Ok(())
}

pub(crate) fn client(w: &Window<'_>, spec: &Value, target: bool, out: &mut Value) -> Result<()> {
    let epoch = number(spec, "epoch")?;
    ensure!(number(w.before, "epoch")? == epoch && number(w.after, "epoch")? == epoch,
        "Client epoch mismatch.");
    let extent = if target { json!([1920,1080]) } else { json!([1280,720]) };
    let refresh = json!(60000);
    let fps = if target { 60_u128 } else { 30 };
    let limit = if target { TARGET_LIMIT } else { MINIMUM_LIMIT };
    let last = w.rows.last().context("Missing measured client frames.")?;
    out["window"] = json!({"firstFrame":w.rows[0]["frame"],"lastFrame":last["frame"]});
    let mut metrics = json!({});
    for field in ["appIntervalNs","cpuTimeNs","inputSampleNs","gpuTimeNs","presentIntervalNs","inputToVisibleNs"] {
        metrics[field] = series(w.rows, field)?;
    }
    out["metrics"] = metrics;
    let mut complete = true;
    let mut on_time = 0_u64;
    let mut misses: Vec<Value> = vec![];
    let mut in_cluster = false;
    let mut sum = 0_u128;
    for frame in w.rows {
        ensure!(number(frame, "epoch")? == epoch, "Client epoch mismatch.");
        if let Some(sample) = duration(frame, "inputSampleNs")? {
            ensure!(sample <= number(frame, "elapsedNs")?, "Client input sample follows its frame publication.");
        }
        for name in ["renderExtent", "outputExtent", "displayMillihz", "qualityProfile"] {
            let Some(actual) = metric(frame, name)? else { complete = false; continue; };
            let expected = match name {
                "displayMillihz" => &refresh,
                "qualityProfile" => &spec[name],
                _ => &extent,
            };
            if expected.is_array() {
                ensure!(actual.as_array().is_some_and(|a| a.len() == 2 && a.iter().all(is_wire_u32)),
                    "Invalid {name} metric.");
            } else {
                ensure!(is_wire_u32(actual), "Invalid {name} metric.");
            }
            ensure!(actual == expected, "Client {name} differs from the frozen profile.");
        }
        ensure!(duration(frame, "appIntervalNs")? != Some(0), "Application interval must be positive.");
        let Some(ns) = duration(frame, "presentIntervalNs")? else {
            complete = false;
            in_cluster = false;
            continue;
        };
        ensure!(ns > 0, "Presentation interval must be positive.");
        sum += ns as u128;
        if ns as u128 * fps <= 1_000_000_000 {
            on_time += 1;
            in_cluster = false;
        } else {
            if !in_cluster {
                misses.push(json!({"firstFrame":frame["frame"],"worstNs":ns}));
                in_cluster = true;
            }
            let active = misses.last_mut().context("Missing deadline miss cluster.")?;
            active["lastFrame"] = frame["frame"].clone();
            let worst = number(active, "worstNs")?.max(ns);
            active["worstNs"] = json!(worst);
        }
    }
    out["onTime"] = json!(on_time);
    out["deadlineMissClusters"] = json!(misses);
    let metrics = &out["metrics"];
    if !complete || ["appIntervalNs", "cpuTimeNs", "presentIntervalNs"].iter()
        .any(|&name| metrics[name]["samples"] != w.rows.len() as u64) {
        out["reason"] = json!("Required frame measurements are unavailable.");
        return Ok(());
    }
    if metrics["inputToVisibleNs"]["samples"] != spec["inputSamples"] {
        out["reason"] = json!("Input-to-visible sample count differs from the frozen requirement.");
        return Ok(());
    }
    let span = number(last, "elapsedNs")? - number(w.before, "elapsedNs")?;
    ensure!(sum.abs_diff(span as u128) <= 2 * limit as u128,
        "Presentation timing does not cover the complete sample window.");
    out["verdict"] = json!("Ready");
    Ok(())
}

pub(crate) fn finish(out: &mut Value, authority: bool, target: bool) -> Result<()> {
    ensure!(out["verdict"] == "Ready", "Timing evidence is incomplete.");
    let (pass, success, failure) = if authority {
        let cost = number(&out["criticalWork"]["statisticsNs"], "p99")? as u128 * 60;
        out["headroomTarget"] = json!(if cost <= 800_000_000 { "Pass" } else { "Fail" });
        (cost <= 1_000_000_000, "Stage 1 server timing gates met.", "Critical-work p99 exceeds one tick.")
    } else {
        let present = &out["metrics"]["presentIntervalNs"];
        let stall_limit = if target { TARGET_LIMIT } else { MINIMUM_LIMIT };
        let latency_limit = if target { 100_000_000 } else { 150_000_000 };
        let pass = number(out, "onTime")? as u128 * 100 >= number(present, "samples")? as u128 * 99
            && number(&present["statisticsNs"], "worst")? <= stall_limit
            && number(&out["metrics"]["inputToVisibleNs"]["statisticsNs"], "p95")? <= latency_limit;
        (pass, "Stage 1 client timing gates met.", "Presentation cadence, stall or input latency gate failed.")
    };
    out["verdict"] = json!(if pass { "Pass" } else { "Fail" });
    out["reason"] = json!(if pass { success } else { failure });
    Ok(())
}
