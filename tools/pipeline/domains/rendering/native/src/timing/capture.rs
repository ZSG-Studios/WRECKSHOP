//! PF1 wire identity, source continuity, and the fixed (start, end] window.
use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};

pub(crate) struct Capture {
    pub rows: Vec<Value>,
    pub finished: bool,
    pub gaps: Vec<Value>,
    pub dropped: u64,
}

pub(super) fn number(row: &Value, key: &str) -> Result<u64> {
    row[key].as_u64().with_context(|| format!("Expected an unsigned integer for {key}."))
}

pub(crate) fn read(text: &str, manifest: &Value, spec: &Value, authority: bool) -> Result<Capture> {
    let (role, kind) = if authority { ("authority", "tick") } else { ("client", "frame") };
    let mut rows = Vec::new();
    let mut gaps = Vec::new();
    let (mut sequence, mut written, mut elapsed, mut lost) = (0_u64, 0_u64, 0_u64, 0_u64);
    let mut last_id = None::<u64>;
    let mut finished = false;
    for (index, line) in text.trim_start_matches('\u{feff}').lines().enumerate() {
        ensure!(!finished, "Unexpected record after end.");
        ensure!(line.trim_start().starts_with('{'), "Expected a typed capture object.");
        let row = crate::strict::parse(line).with_context(|| format!("Invalid PF1 JSON on line {}.", index + 1))?;
        let tag = row["kind"].as_str().context("Expected a typed capture object.")?;
        if index == 0 {
            ensure!(tag == "capture" && row["schemaVersion"].as_u64() == Some(1)
                && row["role"] == role
                && number(&row, "runId")? == number(manifest, "runId")?
                && number(&row, "sessionId")? == number(manifest, "sessionId")?
                && number(&row, "process")? == number(spec, "process")?,
                "Capture identity mismatch.");
            continue;
        }
        if tag == "gap" {
            let first = number(&row, "firstSequence")?;
            let last = number(&row, "lastSequence")?;
            ensure!(sequence.checked_add(1) == Some(first) && first <= last, "Invalid gap range.");
            lost += last - first + 1;
            sequence = last;
            gaps.push(json!({"firstSequence":first,"lastSequence":last}));
            continue;
        }
        if tag == "end" {
            ensure!(number(&row, "attempted")? == sequence && number(&row, "written")? == written
                && number(&row, "droppedRecords")? == sequence - written,
                "Capture footer counts do not reconcile.");
            finished = true;
            continue;
        }
        ensure!(tag == kind || tag == "link", "Unexpected sample kind.");
        ensure!(sequence.checked_add(1) == Some(number(&row, "sequence")?), "Nonconsecutive capture sequence.");
        sequence += 1;
        written += 1;
        let stamp = number(&row, "elapsedNs")?;
        ensure!(stamp >= elapsed, "Local clock went backwards.");
        elapsed = stamp;
        if tag == kind {
            let id = number(&row, kind)?;
            if let Some(previous) = last_id {
                ensure!(id > previous && id - previous - 1 <= lost,
                    "Duplicate or nonconsecutive {kind} identity.");
            }
            // An explicit loss can explain only the jump immediately spanning it.
            lost = 0;
            last_id = Some(id);
            rows.push(row);
        }
    }
    Ok(Capture { rows, finished, gaps, dropped: sequence - written })
}

pub(crate) struct Window<'a> {
    pub before: &'a Value,
    pub rows: &'a [Value],
    pub after: &'a Value,
}

// read() has already checked that all elapsed times are unsigned and nondecreasing.
pub(crate) fn window(rows: &[Value], start: u64, limit: u64) -> Option<Window<'_>> {
    let end = start.checked_add(60_000_000_000)?;
    let first = rows.partition_point(|row| row["elapsedNs"].as_u64() <= Some(start));
    let past = rows.partition_point(|row| row["elapsedNs"].as_u64() <= Some(end));
    let before = rows.get(first.checked_sub(1)?)?;
    let measured = rows.get(first..past)?;
    let last = measured.last()?;
    let after = if last["elapsedNs"].as_u64()? == end { last } else { rows.get(past)? };
    if start.checked_sub(before["elapsedNs"].as_u64()?)? > limit
        || after["elapsedNs"].as_u64()?.checked_sub(end)? > limit {
        return None;
    }
    Some(Window { before, rows: measured, after })
}
