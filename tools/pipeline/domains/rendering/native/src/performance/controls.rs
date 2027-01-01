//! Independent malformed-evidence refusals within their original 18 parent cases.
use super::fixtures::edit;
use crate::timing::{capture, check_manifest, grades, spec};
use anyhow::{Context, Result, ensure};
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
    let mut partial = prefix[..23].to_vec();
    edit(&mut partial, 22, json!({"elapsedNs":17_000_000_000_u64,"criticalWorkNs":{"value":1_000_000_000}}))?;
    let report = crate::timing::prepare(manifest, 0, &partial.join("\n"));
    ensure!(report["verdict"] == "Unavailable"
        && report["reason"] == "Capture is missing its completion footer."
        && report["droppedRecords"] == 1 && report["gaps"] == json!([{"firstSequence":21,"lastSequence":21}])
        && report["stallLedger"].as_array().is_some_and(|rows| rows.len() == 1
            && rows[0]["source"] == "criticalWorkNs" && rows[0]["durationNs"] == 1_000_000_000),
        "Incomplete timing must retain explicit loss and recorded work without inventing a publication stall.");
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
    let mut missing_role_profile = manifest.clone();
    missing_role_profile["clients"][1].as_object_mut()
        .context("Expected the second client profile record.")?.remove("qualityProfile");
    refusal(check_manifest(&missing_role_profile), "Expected an unsigned integer for qualityProfile.")?;

    let mut missing_frame_profile = crate::strict::parse(line)?;
    missing_frame_profile.as_object_mut().context("Expected a client frame record.")?
        .remove("qualityProfile");
    refusal(grades::client(&short_window(&[missing_frame_profile]), spec(manifest, 2), false, &mut json!({})),
        "Missing or malformed metric qualityProfile.")?;

    for name in ["qualityProfile", "displayMillihz"] {
        let mut row = crate::strict::parse(line)?;
        let wrapped = json!([row[name]["value"]]);
        row[name]["value"] = wrapped;
        refusal(grades::client(&short_window(&[row]), spec(manifest, 2), false, &mut json!({})),
            &format!("Invalid {name} metric."))?;
    }
    let row = crate::strict::parse(line)?;
    let mut foreign = row.clone();
    foreign["epoch"] = json!(row["epoch"].as_u64().context("Expected fixture epoch.")? + 1);
    for (before, after) in [(&foreign, &row), (&row, &foreign)] {
        let window = capture::Window { before, rows: std::slice::from_ref(&row), after };
        refusal(grades::client(&window, spec(manifest, 2), false, &mut json!({})), "Client epoch mismatch.")?;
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
