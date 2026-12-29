use super::{digest, positive, refusal, stock};
use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};
use std::path::Path;

const CONTROLS: [&str; 10] = [
    "addon-disabled", "movement-denied", "position-hidden", "contact-hidden",
    "grants-restored", "expired-generation", "bad-second-command", "bad-worker-reply",
    "worker-interrupted", "fresh-worker-control",
];

pub(super) fn tick(anchor: i64, offset: i64) -> Result<i64> {
    ensure!(anchor > 0 && offset >= 0, "Invalid authority tick");
    anchor.checked_add(offset).context("Authority tick overflow")
}

pub(super) fn schedule(original: &Value, anchor: i64) -> Result<Value> {
    let rows = original["Steps"].as_array().context("Missing Full steps")?;
    ensure!(
        rows.len() == 46 && original["AnchorTick"] == anchor && original["SchemaVersion"] == 1
        && original.get("FullDisplay").is_none() && original.get("D29Exercise").is_none()
        && original["Experience"] == "movement" && original["Subject"] == "experiences/movement/multiplayer"
        && rows[0]["Action"] == "Start" && rows[0]["Role"] == "Host"
        && rows[1]["Action"] == "Wait" && rows[1]["Role"] == "Host" && rows[1]["Signal"] == "host-ready",
        "Expected the complete unannotated Full movement plan and matching base"
    );
    let controls: Vec<_> = rows.iter().filter(|r| r["Action"] == "Control").collect();
    ensure!(controls.len() == 10 && original["ProtectedControls"] == json!(CONTROLS),
        "Missing original ten controls");
    for (i, control) in controls.iter().enumerate() {
        ensure!(control["Role"] == "Host" && control["Provider"] == "Daybreak"
            && control["Control"] == CONTROLS[i] && control["BeforeTick"] == tick(anchor, 1120 + 80 * i as i64)?,
            "Original control or fence changed");
    }
    let checkpoints = &CONTROLS[1..5];
    let positions: Vec<_> = rows.iter().enumerate().filter_map(|(i, row)| {
        (row["Action"] == "Wait" && checkpoints.contains(&row["Signal"].as_str()?)).then_some(i)
    }).collect();
    ensure!(positions.len() == 4, "Missing or repeated display checkpoint");
    let mut requests = Vec::new();
    for (i, offset) in [1214, 1294, 1376, 1469].into_iter().enumerate() {
        let wait = &rows[positions[i]];
        let signal = &original["Signals"][checkpoints[i]];
        ensure!(wait["Role"] == "Host" && wait["Signal"] == checkpoints[i]
            && signal["Kind"] == "ConfirmedTick" && signal["SourceRole"] == "Host"
            && signal["Tick"] == tick(anchor, offset)?, "Full display checkpoint changed");
        if i == 0 { continue; }
        let control = &rows[positions[i] - 1];
        ensure!(positions[i] == positions[i-1] + 2 && control["Action"] == "Control"
            && control["Control"] == checkpoints[i], "Full display fence or adjacency changed");
        requests.push(json!({
            "Step":(["HidePosition","HideContact","Restore"][i-1]),
            "PriorTick":original["Signals"][checkpoints[i-1]]["Tick"],
            "WakeTick":tick(anchor, [1240,1320,1400][i-1])?,
            "BeforeTick":control["BeforeTick"], "SampleTick":signal["Tick"]
        }));
    }
    Ok(json!({"SchemaVersion":1,"AnchorTick":anchor,"Requests":requests}))
}

pub(super) fn materialize(work: &Path, anchor: i64) -> Result<Value> {
    let mut original = stock::original(work, anchor)?;
    let display = schedule(&original, anchor)?;
    for (i, expected) in [[1214,1240,1280,1294], [1294,1320,1360,1376], [1376,1400,1440,1469]].iter().enumerate() {
        for (field, offset) in ["PriorTick","WakeTick","BeforeTick","SampleTick"].into_iter().zip(expected) {
            ensure!(display["Requests"][i][field] == tick(anchor, *offset)?, "Original {field} differs");
        }
    }
    original["FullDisplay"] = display;
    Ok(original)
}

pub(super) fn check_binding(plan: &Value, anchor: i64) -> Result<()> {
    let mut plain = plan.clone();
    plain.as_object_mut().context("Expected binding plan")?.remove("FullDisplay");
    ensure!(plan["FullDisplay"] == schedule(&plain, anchor)?, "Full display plan differs");
    Ok(())
}

fn annotate(original: &Value, steps: Vec<Value>, display: &Value) -> Value {
    let mut result = original.clone();
    result["ProtectedControls"] = Value::Array(steps.iter().filter(|r| r["Action"] == "Control")
        .map(|r| r["Control"].clone()).collect());
    result["Steps"] = Value::Array(steps);
    result["D29Exercise"] = json!("FullDisplay");
    result["FullDisplay"] = display.clone();
    result
}

// The producer removes three denial controls and resumes movement after the prior wait.
fn project(original: &Value, display: &Value, anchor: i64) -> Result<Value> {
    let mut steps = Vec::new();
    for row in original["Steps"].as_array().context("Missing plan steps")? {
        if matches!(row["Control"].as_str(), Some("position-hidden"|"contact-hidden"|"grants-restored")) {
            continue;
        }
        steps.push(row.clone());
        if row["Action"] == "Wait" && row["Signal"] == "movement-denied" {
            steps.push(json!({"Action":"Control","Role":"Host","Provider":"Daybreak",
                "Control":"grants-restored","BeforeTick":tick(anchor,1280)?}));
        }
    }
    Ok(annotate(original, steps, display))
}

// Closed review reconstructs independently, relocating the original restoration
// to the first display fence. Execution bytes never become the binding plan.
pub(super) fn open(bytes: &[u8], plan: &Value, review: &Value, launcher: &Value, receipt: &Value) -> Result<Value> {
    let original = &review["OriginalPlan"];
    let pins = [&review["PlanSha256"], &launcher["materializedPlanSha256"], &receipt["materializedPlanSha256"]];
    ensure!(launcher["mode"] == "Full" && receipt["mode"] == "Full"
        && original.is_object() && original.get("FullDisplay").is_none() && plan["FullDisplay"].is_object()
        && pins.iter().all(|p| p.as_str().is_some_and(|s| s.len() == 64
            && s.bytes().all(|b| b.is_ascii_digit() || (b'A'..=b'F').contains(&b)))),
        "Missing independently reviewed closed Full display intake");
    let sha = digest(bytes);
    ensure!(pins.iter().all(|p| p.as_str() == Some(sha.as_str())), "Full display plan bytes differ from the independent pin");
    let split = review.get("ControlExercise").is_some() || plan.get("D29Exercise").is_some();
    if split {
        ensure!(review["ControlExercise"] == "FullDisplay" && plan["D29Exercise"] == "FullDisplay",
            "Unexpected reviewed Full display control exercise");
    }
    let actual = crate::strict::parse(std::str::from_utf8(bytes)?)
        .context("Expected one closed Full display plan object")?;
    let anchor = positive(&launcher["anchorTick"], "anchor")?;
    let display = schedule(original, anchor)?;
    let mut binding = original.clone();
    binding["FullDisplay"] = display.clone();
    check_binding(&binding, anchor)?;
    let rebuilt = if split {
        let rows = original["Steps"].as_array().context("Expected stock steps")?;
        let mut restore = rows.iter().find(|r| r["Action"] == "Control" && r["Control"] == "grants-restored")
            .context("Missing original restoration")?.clone();
        restore["BeforeTick"] = display["Requests"][0]["BeforeTick"].clone();
        let projected = rows.iter().filter_map(|row| {
            if row["Action"] != "Control" { return Some(row.clone()); }
            match row["Control"].as_str() {
                Some("position-hidden") => Some(restore.clone()),
                Some("contact-hidden"|"grants-restored") => None,
                _ => Some(row.clone()),
            }
        }).collect();
        annotate(original, projected, &display)
    } else {
        binding.clone()
    };
    ensure!(actual == rebuilt && &actual == plan, "Full display independently reconstructed plan differs");
    let mut transitions = Vec::new();
    for request in display["Requests"].as_array().context("Missing display transitions")? {
        let step = crate::strict::text(request, "Step")?;
        let wake = positive(&request["WakeTick"], "wake")?;
        transitions.push(json!({"Step":format!("{}{}",step[..1].to_ascii_lowercase(), &step[1..]),
            "WakeOffset":wake - anchor}));
    }
    Ok(json!({"Plan":actual,"BindingPlan":binding,"PlanSha256":sha,"SplitDisplay":split,
        "Application":review["Application"],"Schedule":{"SchemaVersion":1,"Mode":"Full","Transitions":transitions}}))
}

pub(super) fn exercise(id: &str, case: &Value, work: &Path) -> Result<Value> {
    let anchor = positive(&case["anchor"], "anchor")?;
    let original = stock::original(work, anchor)?;
    let display = schedule(&original, anchor)?;
    if id == "standalone-clock" {
        let wakes: Vec<_> = display["Requests"].as_array().context("Missing display requests")?
            .iter().map(|r| r["WakeTick"].clone()).collect();
        ensure!(json!(wakes) == case["wakes"] && wakes.len() == 3, "Standalone display wakes differ");
        return Ok(json!({"anchor":anchor,"wakes":wakes}));
    }
    let plan = project(&original, &display, anchor)?;
    let bytes = serde_json::to_vec(&plan)?;
    let pin = digest(&bytes);
    let mut launcher = json!({"mode":"Full","anchorTick":anchor,"materializedPlanSha256":pin});
    let mut receipt = json!({"mode":"Full","materializedPlanSha256":pin});
    let mut review = json!({"PlanSha256":pin,"OriginalPlan":original,"ControlExercise":"FullDisplay"});
    let opened = open(&bytes, &plan, &review, &launcher, &receipt)?;
    ensure!(opened["SplitDisplay"] == true && opened["PlanSha256"] == pin
        && original.get("FullDisplay").is_none(), "Original plan or selected pin changed");
    let mut counts = json!({});
    for (key, part, rows, expected) in [
        ("stockSteps","BindingPlan","Steps",46), ("stockControls","BindingPlan","ProtectedControls",10),
        ("executionSteps","Plan","Steps",44), ("executionControls","Plan","ProtectedControls",8),
    ] {
        let n = opened[part][rows].as_array().context("Missing projected rows")?.len();
        ensure!(n == expected && case[key].as_u64() == Some(n as u64), "Unexpected {key}");
        counts[key] = json!(n);
    }
    let mut refusals = Vec::new();
    for i in 0..3 {
        let mut altered = [launcher.clone(), receipt.clone(), review.clone()];
        let field = if i == 2 { "PlanSha256" } else { "materializedPlanSha256" };
        altered[i][field] = json!([pin]);
        refusals.push(refusal(open(&bytes, &plan, &altered[2], &altered[0], &altered[1]),
            "Missing independently reviewed closed Full display intake")?);
    }
    let wrapped = [b"[".as_slice(), bytes.as_slice(), b"]".as_slice()].concat();
    refusals.push(refusal(open(&wrapped, &plan, &review, &launcher, &receipt), "plan bytes differ from the independent pin")?);
    let wrapped_pin = json!(digest(&wrapped));
    review["PlanSha256"] = wrapped_pin.clone();
    launcher["materializedPlanSha256"] = wrapped_pin.clone();
    receipt["materializedPlanSha256"] = wrapped_pin;
    refusals.push(refusal(open(&wrapped, &plan, &review, &launcher, &receipt), "Expected one closed Full display plan object")?);
    Ok(json!({"counts":counts,"planSha256":pin,"refusals":refusals}))
}
