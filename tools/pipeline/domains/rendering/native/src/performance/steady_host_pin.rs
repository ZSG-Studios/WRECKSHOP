//! Inert Steady manifest admission across one closed fixture, never timing proof.
use super::fixtures::{Fixtures, edit};
use crate::{strict, timing};
use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};
use std::{fs, path::Path};

#[path = "paired_measurement_fixture.rs"]
mod paired_measurement_fixture;

const HOST_MISMATCH: &str = "Host PF1 capture differs from the closed collection.";

fn write_json(path: &Path, record: &Value) -> Result<String> {
    let bytes = serde_json::to_vec(record)?;
    let sha = strict::digest(&bytes);
    fs::write(path, bytes)?;
    Ok(sha)
}

fn close_fixture(run: &Path, collection: &Value, plan_sha: &str) -> Result<()> {
    let collection_sha = write_json(&run.join("daybreak-collection.json"), collection)?;
    let steady_sha = write_json(&run.join("logs/steady-result.json"), &json!({
        "mode":"Steady","sessionId":22,"planSha256":plan_sha,"collectionSha256":collection_sha
    }))?;
    let launcher_sha = write_json(&run.join("launcher.json"), &json!({
        "command":"live-session","result":"pass","released":true,
        "collectionScope":"windows-live-steady","logSha256":{"steady-result.json":steady_sha}
    }))?;
    write_json(&run.join("result.json"), &json!({
        "launcher":"launcher.json","launcherSha256":launcher_sha,"exitCode":0,"result":"pass"
    }))?;
    Ok(())
}

fn assert_refused(run: &Path, expected: &str) -> Result<()> {
    let error = timing::steady_manifest(run).err().context("Steady manifest unexpectedly accepted")?;
    ensure!(format!("{error:#}") == expected, "Expected {expected:?}, observed {error:#}");
    Ok(())
}

pub(super) fn exercise(fixtures: &Fixtures, work: &Path) -> Result<Value> {
    let run = work.join("steady");
    fs::create_dir(&run)?;
    fs::create_dir(run.join("logs"))?;

    let mut rows: [Vec<String>; 3] = std::array::from_fn(|i| fixtures.lines[i][..3].to_vec());
    for role in &mut rows {
        edit(role, 0, json!({"originQpc":{"value":{"count":1_000_000,"gap":0,"hz":10_000_000}}}))?;
        role.push(json!({"kind":"end","attempted":2,"written":2,"droppedRecords":0}).to_string());
    }
    let [host, a, b] = rows.each_ref().map(|role| role.join("\n") + "\n");
    for (stem, bytes) in [("Host", &host), ("A", &a), ("B", &b)] {
        fs::write(run.join(format!("{stem}.trace.jsonl")), bytes)?;
    }
    let journal = b"independent authored authority journal\n";
    fs::write(run.join("authority-journal.jsonl"), journal)?;
    let (host_pin, a_pin, b_pin) = (
        strict::digest(host.as_bytes()), strict::digest(a.as_bytes()), strict::digest(b.as_bytes())
    );
    let original = json!({"records":{
        "Host":{"sourceSha256":strict::digest(journal),"traceSha256":host_pin},
        "A":{"sourceSha256":a_pin},"B":{"sourceSha256":b_pin}
    }});
    let script = b"input 901\n";
    let a_script = run.join("A.script");
    let b_script = run.join("B.script");
    fs::write(&a_script, script)?;
    fs::write(&b_script, script)?;
    let script_sha = strict::digest(script);
    let plan_sha = write_json(&run.join("materialized-plan.json"), &json!({
        "AnchorTick":0, "Scripts":{
            "A:1":{"Path":a_script,"Sha256":script_sha},
            "B:1":{"Path":b_script,"Sha256":script_sha}
        }
    }))?;

    close_fixture(&run, &original, &plan_sha)?;
    let original_launcher = strict::digest(&fs::read(run.join("launcher.json"))?);
    let original_result = strict::digest(&fs::read(run.join("result.json"))?);
    let manifest = timing::steady_manifest(&run)?;
    ensure!(manifest["runId"] == 11 && manifest["sessionId"] == 22
        && manifest["authority"]["process"] == 1
        && manifest["authority"]["firstTick"] == 901
        && manifest["authority"]["startNs"] == 15_008_333_333_u64
        && manifest["authority"]["traceSha256"] == original["records"]["Host"]["traceSha256"]
        && manifest["evidence"]["workloadVerified"] == false
        && manifest["evidence"]["presentationVerified"] == false,
        "Steady Host manifest changed or awarded evidence from the fixture");
    for (i, stem) in ["A", "B"].into_iter().enumerate() {
        let client = &manifest["clients"][i];
        ensure!(client["process"] == i + 2 && client["epoch"] == 1
            && client["inputSamples"] == 1 && client["startNs"] == 15_008_333_333_u64
            && client["traceSha256"] == original["records"][stem]["sourceSha256"],
            "Steady {stem} manifest lost its original binding");
    }

    // Change only Host PF1 bytes; identity, sequence, timing and journal stay original.
    edit(&mut rows[0], 2, json!({"criticalWorkNs":{"value":8_000_001}}))?;
    fs::write(run.join("Host.trace.jsonl"), rows[0].join("\n") + "\n")?;
    assert_refused(&run, HOST_MISMATCH)?;
    fs::write(run.join("Host.trace.jsonl"), &host)?;

    // Preserve the ancestor hash chain so refusal must reach the Host pin.
    let mut absent = original.clone();
    absent["records"]["Host"].as_object_mut().context("Expected Host object")?.remove("traceSha256");
    close_fixture(&run, &absent, &plan_sha)?;
    assert_refused(&run, "missing traceSha256")?;

    let mut crossed = original.clone();
    crossed["records"]["Host"]["traceSha256"] = original["records"]["A"]["sourceSha256"].clone();
    close_fixture(&run, &crossed, &plan_sha)?;
    assert_refused(&run, HOST_MISMATCH)?;

    close_fixture(&run, &original, &plan_sha)?;
    let mut crossed_client = original.clone();
    crossed_client["records"]["B"]["sourceSha256"] = original["records"]["A"]["sourceSha256"].clone();
    close_fixture(&run, &crossed_client, &plan_sha)?;
    assert_refused(&run, "B capture differs from the closed collection.")?;
    close_fixture(&run, &original, &plan_sha)?;
    ensure!(timing::steady_manifest(&run)? == manifest, "Restored Steady manifest differs");

    let pair = paired_measurement_fixture::exercise(&run, work);
    ensure!(strict::digest(&fs::read(run.join("launcher.json"))?) == original_launcher
        && strict::digest(&fs::read(run.join("result.json"))?) == original_result
        && timing::steady_manifest(&run)? == manifest,
        "Original Steady fixture was not restored byte-for-byte after paired verification");
    let pair = pair?;
    Ok(json!({"synthetic":true, "pairedMeasurement":pair, "originalManifest":true, "changedHost":HOST_MISMATCH,
        "absentHost":"missing traceSha256","crossedHost":HOST_MISMATCH,
        "crossedClient":"B capture differs from the closed collection."}))
}
