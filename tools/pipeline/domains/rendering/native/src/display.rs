//! Offline Full display cases and independently supplied public evidence.
mod plan;
mod readiness;
mod recipient;
mod settings;
mod stock;
mod public;
mod viewer;
pub(crate) use stock::pin;

pub(crate) fn review(input:&Value, full:bool)->Result<Value>{
    if full {return public::review(input);}
    // Only the full route holds the launcher record that qualifies an interruption.
    ensure!(input["WorkerJoin"]["interruption"].is_null(),
        "The projection alone cannot establish a worker interruption");
    viewer::review(input)
}

use crate::strict::digest;
use anyhow::{Context, Result, bail, ensure};
use serde_json::{Value, json};
use std::path::Path;

const SOURCE: &str = "tools/pipeline/domains/rendering/native/src/display.rs";

fn integer(value: &Value, field: &str) -> Result<i64> {
    value.as_i64().with_context(|| format!("Invalid observation integer for {field}"))
}

fn positive(value: &Value, field: &str) -> Result<i64> {
    let n = integer(value, field)?;
    ensure!(n > 0, "Expected positive {field}");
    Ok(n)
}

fn refusal<T>(result: Result<T>, expected: &str) -> Result<String> {
    let error = result.err().context("Expected a refusal but the evidence was accepted")?;
    let text = error.to_string();
    ensure!(!expected.is_empty() && text.contains(expected), "Expected {expected}, observed {text}");
    Ok(text)
}

// Frozen transcript names are distinct from the assertions and inputs in each case.
fn label(id: &str) -> Result<&'static str> {
    Ok(match id {
        "readiness-complete" => "PASS existing complete evidence",
        "readiness-partial-publication" => "PASS delayed original publication completed across two writes",
        "readiness-delayed-admission" => "PASS delayed timed admission and original B publication",
        "readiness-missing-admission" => "PASS publication contradicts missing timed admission",
        "readiness-watchdog" => "PASS never ready by existing watchdog",
        "readiness-wake-cutoff" => "PASS ready only at first wake",
        "readiness-read-overrun" => "PASS expired during complete read",
        "readiness-malformed-row" => "PASS malformed complete row",
        "readiness-contradictory-publication" => "PASS contradictory complete B publication",
        "readiness-duplicate-publication" => "PASS duplicate complete B publication",
        "readiness-conflicting-publications" => "PASS matching and contradictory B publications",
        "readiness-replaced-original" => "PASS replaced original record",
        "readiness-wrong-mode" => "PASS selected route cannot use Full binding",
        "retry-regressing-clock" => "PASS authority tick regressed between reads",
        "retry-changed-a" => "PASS changed original A during B retry",
        "marker-order" => "PASS viewerDisplay precedes its same-tick commit",
        "publication-order" => "PASS publishState precedes its same-tick commit",
        "native-result-array" => "PASS: array native acceptance",
        "verdict-status-array" => "PASS: array acquired verdict",
        "accepted-run-number" => "PASS: numeric accepted run",
        "accepted-session-array" => "PASS: array accepted session",
        "verdict-kind-array" => "PASS: array verdict kind",
        "verdict-digest-array" => "PASS: array verdict request digest",
        "authority-kind-array" => "PASS: array authority kind",
        "incomplete-ticks-text" => "PASS: text incomplete tick count",
        "worker-drops-array" => "PASS: array worker drop count",
        "standalone-clock" => "PASS standalone display schedule loads its own clock",
        "closed-split-binding" => "PASS closed display binds original 46 steps and retains 44 execution steps",
        "cue-worker-interruption" => "PASS cue completion from the qualified interrupted worker",
        _ => bail!("Unknown rendering-display case {id}"),
    })
}

fn publish_order(row: &Value, commit: &Value) -> Result<()> {
    ensure!(
        positive(&row["tick"], "published tick")? == positive(&commit["tick"], "commit tick")?
            && positive(&row["sequence"], "published sequence")? < positive(&commit["sequence"], "commit sequence")?,
        "Viewer display observation must precede its same-tick commit"
    );
    Ok(())
}

fn check_order(case: &Value, kind: &str) -> Result<Value> {
    ensure!(case["kind"] == kind, "Wrong publication kind");
    let tick = positive(&case["targetTick"], "target tick")?;
    let seq = positive(&case["sequence"], "sequence")?;
    let end = positive(&case["commitSequence"], "commit sequence")?;
    let commit = json!({"kind":"laneCommit","tick":tick,"sequence":end});
    let mut row = json!({"kind":kind,"tick":tick,"sequence":seq});
    publish_order(&row, &commit)?;
    let reason = "must precede its same-tick commit";
    row["sequence"] = json!(end.checked_add(1).context("sequence overflow")?);
    let late = refusal(publish_order(&row, &commit), reason)?;
    row["sequence"] = json!(seq);
    row["tick"] = json!(tick.checked_add(1).context("tick overflow")?);
    let other = refusal(publish_order(&row, &commit), reason)?;
    Ok(json!({"kind":kind,"tick":tick,"sequence":seq,"commit":end,"refusals":[late,other]}))
}

pub fn run(id: &str, case: &Value, inputs: &Value, work: &Path) -> Result<Value> {
    let expected_label = label(id)?;
    ensure!(case["id"] == id && case["source"] == SOURCE && case["selector"] == id
        && case["label"] == expected_label, "Mismatched rendering-display selector or label");
    ensure!(inputs.as_object().is_some_and(|m| m.is_empty()), "rendering-display takes no external inputs");
    let evidence = match id {
        "standalone-clock" | "closed-split-binding" => plan::exercise(id, case, work)?,
        "cue-worker-interruption" => viewer::exercise_cue_worker(case)?,
        "marker-order" => check_order(case, "viewerDisplay")?,
        "publication-order" => check_order(case, "publishState")?,
        _ if id.starts_with("readiness-") || id.starts_with("retry-") => readiness::exercise(id, case, work)?,
        _ => settings::exercise(id, case)?,
    };
    Ok(json!({"id":id, "label":expected_label, "evidence":evidence}))
}
