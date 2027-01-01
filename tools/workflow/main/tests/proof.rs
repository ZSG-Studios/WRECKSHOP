mod support;
use serde_json::json;
use std::fs;
use support::*;
#[test]
fn verify_actual_join_and_changed_inputs() {
    let f = Fixture::new();
    let t = f.edit();
    f.no(
        COD,
        &["take", ID, &t, &f.queue(), "CHECK-1"],
        "Waiting for Claude",
    );
    f.lead();
    f.no(CLA, &["take", ID, &t, &f.queue(), "CHECK-1"], "Only Codex");
    f.no(COD, &["take", ID, &t, &f.queue(), "CHECK"], "named RELEASE");
    f.put(FILE, "drift");
    f.no(
        COD,
        &["take", ID, &t, &f.queue(), "CHECK-1"],
        "Inputs changed",
    );
    f.put(FILE, "after");
    f.take(&t);
    f.no(COD, &["take", ID, &t, &f.queue(), "CHECK-1"], "phase");
    f.no(CLA, &["release", ID, &t, "withdraw"], "phase");
    let pass = &["pass", ID, &t, "CHECK-1", RES];
    f.no(CLA, pass, "Only Codex");
    f.original("fail");
    f.no(COD, pass, "ordinary");
    let mut v = f.original("pass");
    v["diagnostic"] = json!(true);
    f.put(RES, &v.to_string());
    f.no(COD, pass, "ordinary");
    let mut v = f.original("pass");
    v["selections"][0]["completed"] = json!([]);
    f.put(RES, &v.to_string());
    f.no(COD, pass, "did not complete");
    let mut v = f.original("pass");
    f.put(&format!("{DIR}/selection-1.json"), "{}");
    f.no(COD, pass, "disagree");
    v["selections"][0]["sources"][0]["sha256"] = json!("wrong");
    f.put(RES, &v.to_string());
    f.put(
        &format!("{DIR}/selection-1.json"),
        &v["selections"][0].to_string(),
    );
    f.no(COD, pass, "plan and result");
    let plan_path = format!("{DIR}/plan.json");
    let mut plan: serde_json::Value =
        serde_json::from_slice(&fs::read(f.0.join(&plan_path)).unwrap()).unwrap();
    plan["selections"][0]["sources"] = v["selections"][0]["sources"].clone();
    f.put(&plan_path, &plan.to_string());
    f.no(COD, pass, "source binding");
    let mut v = f.original("pass");
    f.put(&plan_path, &v.to_string());
    f.no(COD, pass, "plan and result");
    v["startedUtc"] = json!("2000-01-01T00:00:00Z");
    f.put(RES, &v.to_string());
    f.no(COD, pass, "predates Codex pickup");
    let mut v = f.original("pass");
    v.as_object_mut().unwrap().remove("finishedUtc");
    f.put(RES, &v.to_string());
    f.no(COD, pass, "UTC timestamp");
    let mut v = f.original("pass");
    v["selections"].as_array_mut().unwrap().push(json!({}));
    f.put(RES, &v.to_string());
    f.no(COD, pass, "Missing requested cases");
    f.original("pass");
    f.put(FILE, "drift");
    f.no(COD, pass, "drifted");
    f.put(FILE, "after");
    let result = f.ok(COD, pass);
    assert_eq!(
        result["claim"]["receipt"]["requires_independent_review"],
        true
    );
    assert_eq!(
        result["claim"]["receipt"]["sha256"].as_str().unwrap().len(),
        64
    );
    f.ok(CLA, &["release", ID, &t, "Sent for independent review"]);
    assert_eq!(
        fs::read_to_string(f.0.join("markdowns/issues.md")).unwrap(),
        REGISTER
    );
    assert_eq!(fs::read_to_string(f.0.join(FILE)).unwrap(), "after");
}
