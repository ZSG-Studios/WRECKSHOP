//! Independent malformed-evidence refusals within their original 18 parent cases.
use super::fixtures::edit;
use crate::timing::{capture, check_manifest, grades, spec};
use anyhow::{Result, ensure};
use serde_json::{Value, json};

fn refusal<T>(value: Result<T>, reason: &str) -> Result<()> {
    match value {
        Ok(_) => anyhow::bail!("Accepted malformed evidence. Expected {reason}"),
        Err(err) => ensure!(err.to_string() == reason, "Expected {reason} Received {err}"),
    }
    Ok(())
}

pub(super) fn check_gap(manifest: &Value, lines: &[String]) -> Result<()> {
    let mut prefix = lines[..24].to_vec();
    prefix[21] = json!({"kind":"gap","firstSequence":21,"lastSequence":21}).to_string();
    edit(&mut prefix, 23, json!({"tick":923,"completed":923,"scheduled":923}))?;
    refusal(capture::read(&prefix.join("\n"), manifest, spec(manifest, 0), true),
        "Duplicate or nonconsecutive tick identity.")
}

pub(super) fn check_header(manifest: &Value, line: &str) -> Result<()> {
    let expected = spec(manifest, 2);
    refusal(capture::read(&format!("[{line}]"), manifest, expected, false),
        "Expected a typed capture object.")?;
    let mut header = crate::strict::parse(line)?;
    header["role"] = json!(["client"]);
    refusal(capture::read(&header.to_string(), manifest, expected, false), "Capture identity mismatch.")?;
    let mut wrong = manifest.clone();
    wrong["scope"] = json!(["windows-live"]);
    refusal(check_manifest(&wrong), "Invalid Stage 1 performance manifest.")
}

fn short_window(rows: &[Value]) -> capture::Window<'_> {
    capture::Window { before:&rows[0], rows, after:&rows[rows.len()-1] }
}

pub(super) fn check_partial(manifest: &Value, lines: &[String]) -> Result<()> {
    let mut rows = [crate::strict::parse(&lines[100])?, crate::strict::parse(&lines[101])?,
        crate::strict::parse(&lines[102])?];
    rows[0]["presentIntervalNs"]["value"] = json!(34000000);
    rows[2]["presentIntervalNs"]["value"] = json!(34000000);
    let mut partial = json!({"verdict":"Unavailable"});
    grades::client(&short_window(&rows), spec(manifest, 2), false, &mut partial)?;
    ensure!(partial["verdict"] == "Unavailable" &&
        partial["deadlineMissClusters"].as_array().is_some_and(|clusters| clusters.len() == 2),
        "Missing presentation evidence joined two separate deadline misses.");
    rows[1]["appIntervalNs"]["value"] = json!(0);
    refusal(grades::client(&short_window(&rows[1..2]), spec(manifest, 2), false, &mut json!({})),
        "Application interval must be positive.")
}

pub(super) fn check_shape(manifest: &Value, line: &str) -> Result<()> {
    for name in ["qualityProfile", "displayMillihz"] {
        let mut row = crate::strict::parse(line)?;
        let wrapped = json!([row[name]["value"]]);
        row[name]["value"] = wrapped;
        refusal(grades::client(&short_window(&[row]), spec(manifest, 2), false, &mut json!({})),
            &format!("Invalid {name} metric."))?;
    }
    Ok(())
}

pub(super) fn check_cutoff() -> Result<()> {
    let rows: Vec<Value> = [15_000_000_000_u64,75_000_000_000,75_000_000_000,75_000_000_001]
        .iter().enumerate().map(|(i, at)| json!({"sequence":i+1,"elapsedNs":at,
            "tick":901+i,"completed":900+i,"scheduled":900+i,"debt":0})).collect();
    let w = capture::window(&rows, 15_000_000_000, 1)
        .ok_or_else(|| anyhow::anyhow!("Closing sample was omitted."))?;
    ensure!(w.rows.len() == 2 && w.rows[1]["sequence"] == 3 && w.after["sequence"] == 3,
        "Closing clock tie omitted or settlement tail counted.");
    refusal(grades::authority(&w, &mut json!({})), "Authority tick identity differs from the committed count.")
}
