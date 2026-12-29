use super::{clock, json, read, Outcome, Value};
use std::path::Path;

const RETIRE: &str = "Missing replacement retirement before timeout";
const BIND: &str = "Native expiry evidence differs from the observed rejoin binding";
const MOTION: &str = "Missing complete single-effect motion evidence";
const TIMING: &str = "Native expiry events differ from the observed rejoin timing";

fn positive(v: &Value) -> u64 {
    v.as_u64().filter(|&n|n>0).expect("expected a positive observed coordinate")
}

// Native identities must be positive signed integers. Equality on JSON values
// alone also accepts two missing fields (both index as null).
fn native_id(value: &Value) -> bool {
    value.as_i64().is_some_and(|n| n > 0)
}

fn native(e: &Value) -> Outcome {
    let (claim,binding,j) = (&e["claim"], &e["binding"], &e["journal"]);
    let (old,new,retire) = (&e["old"],&e["new"],&e["retirement"]);
    for field in ["run", "session", "host", "clockInstance", "clockEpoch", "player",
                  "oldProcess", "newProcess", "oldPeer", "newPeer", "oldEpoch", "newEpoch"] {
        if !native_id(&binding[field]) { return Err(BIND); }
    }
    if positive(&binding["oldEpoch"]) >= positive(&binding["newEpoch"]) { return Err(BIND); }
    if binding["run"] != e["session"] || binding["session"] != e["session"] ||
        binding["host"] != e["host"] || binding["player"] != old["player"] ||
        binding["oldProcess"] != old["process"] || binding["newProcess"] != new["process"] ||
        binding["oldPeer"] != old["peer"] || binding["newPeer"] != new["peer"] ||
        binding["oldEpoch"] != old["epoch"] || binding["newEpoch"] != new["epoch"] ||
        claim["originalRef"] != old["sequence"] || claim["retirementRef"] != retire["sequence"] ||
        claim["admissionRef"] != new["sequence"] { return Err(BIND); }
    if claim["schema"] != 2 || claim["domain"] != "native-binary64-seconds" {
        return Err("Unsupported exact snapshot schema or domain");
    }
    let (h,rows,t) = (&j["header"],j["rows"].as_array().expect("native journal"),&j["footer"]);
    if h["kind"] != "authorityCapture" || h["schemaVersion"] != 1 || h["process"] != e["host"] ||
        h["runId"] != e["session"] || h["sessionId"] != e["session"] || rows.len() != 4 ||
        t["kind"] != "end" || t["complete"] != true || t["stopComplete"] != true || t["droppedRecords"] != 0 ||
        t["incompleteTicks"] != 0 || t["workerTelemetryDrops"] != 0 || t["written"] != rows.len() ||
        t["attempted"] != rows.len() || rows[3]["kind"] != "hostStop" || rows[3]["appExitCode"] != 0 ||
        rows[3]["tick"] != t["lastTick"] || rows.iter().enumerate().any(|(i,x)| x["sequence"] != i+1) {
        return Err("incomplete native journal");
    }
    let (a,b,c) = (&rows[0], &rows[1], &rows[2]);
    if a["kind"] != "admittedPeer" || b["kind"] != "retiredPeer" || b["reason"] != "replacement" ||
        c["kind"] != "admittedPeer" || claim["originalRef"] != a["sequence"] ||
        claim["retirementRef"] != b["sequence"] || claim["admissionRef"] != c["sequence"] ||
        a["clockInstance"] != binding["clockInstance"] || a["clockEpoch"] != binding["clockEpoch"] ||
        old["peer"] == new["peer"] { return Err(BIND); }
    for (point,owner) in [(a,old),(b,old),(c,new)] {
        if ["tick","peer","epoch","player"].iter().any(|key| !native_id(&point[*key])) {
            return Err(BIND);
        }
        if point["peer"] != owner["peer"] || point["epoch"] != owner["epoch"] || point["player"] != owner["player"] {
            return Err(BIND);
        }
    }
    let bits = [claim["deadlineBits"].clone(),claim["retirementBits"].clone(),claim["admissionBits"].clone()];
    let clock = (positive(&binding["clockInstance"]),positive(&binding["clockEpoch"]));
    match clock::before(&b["nativeSnapshot"],&b["nativePoint"],&c["nativePoint"],positive(&b["sequence"]),clock,&bits) {
        Err("before expiry" | "missing event point") => return Err(RETIRE),
        Err("clock differs") => return Err("Native clock is absent or differs across observations"),
        other => other?,
    }
    if positive(&a["tick"]) > positive(&old["tick"]) || positive(&b["tick"]) < positive(&old["tick"]) ||
        positive(&b["tick"]) > positive(&c["tick"]) || positive(&c["tick"]) > positive(&e["baseline"]["tick"]) ||
        b["elapsedNs"] != retire["elapsedNs"] || c["elapsedNs"] != new["elapsedNs"] { return Err(TIMING); }
    Ok(())
}

pub fn verify(e: &Value, proof: &str, expected: &Value) -> Outcome {
    if e["proof"] != proof || e["session"] != 77 || e["anchor"] != 3000 || e["host"] != 80 ||
        e["run"] != "offline-fixture" || e["droppedRecords"] != 0 { return Err("Wrong or incomplete rejoin evidence envelope"); }
    let (life,old,new,r,base) = (&e["lifecycle"],&e["old"],&e["new"],&e["retirement"],&e["baseline"]);
    let (started,exit,start,attempt) = (positive(&life["started"]),positive(&life["exit"]),positive(&life["start"]),positive(&life["attempt"]));
    if started >= exit || started >= start || exit == start || attempt < start ||
        old["process"] != life["original"] || new["process"] != life["replacement"] ||
        old["process"] == new["process"] || old["process"] == e["host"] || new["process"] == e["host"] {
        return Err("Missing distinct observed process order");
    }
    if old["player"] != new["player"] || positive(&new["generation"]) <= positive(&old["generation"]) ||
        old["owner"] != old["generation"] || old["tick"] != 3094 || old["x"] != expected["OriginalXmm"] ||
        old["hits"] != expected["OriginalHits"] || old["body"] != "lane" {
        return Err("Original holding state or replacement generation differs");
    }
    if [old,r,new,base].iter().any(|x| x["host"] != e["host"]) || r["reason"] != "replaced" ||
        r["generation"] != old["generation"] || positive(&r["sequence"]) >= positive(&new["sequence"]) ||
        positive(&new["sequence"]) >= positive(&base["sequence"]) ||
        positive(&new["elapsedNs"]) < positive(&r["elapsedNs"]) { return Err(RETIRE); }
    native(e)?;
    if proof == "crash-rejoin-inside-timeout" {
        if life["exitKind"] != "Crash" || exit >= start { return Err("Replacement did not follow the observed crash exit"); }
    } else if attempt >= exit { return Err("No observed live-process overlap"); }
    if e["recipient"] != *base || base.get("owner") != Some(&Value::Null) || base["first"] != true ||
        base["generation"] != new["generation"] || base["process"] != new["process"] || base["body"] != old["body"] ||
        !(3094..=3210).contains(&positive(&base["tick"])) || base["x"] != expected["BaselineXmm"] ||
        base["hits"] != expected["BaselineHits"] || base["revision"] != 22 || base["cues"] != json!([]) {
        return Err("Replacement baseline disagrees or replayed a cue");
    }
    let m = &e["motion"];
    let effects = e["effects"].as_array().ok_or(MOTION)?;
    let ticks: Vec<u64> = (positive(&base["tick"])..=3254).collect();
    if e["ticks"] != json!(ticks) || effects.len() != 1 || m["peak"] != 1 || m["tick"] != 3254 ||
        m["owner"] != new["generation"] || m["generation"] != new["generation"] || m["host"] != e["host"] ||
        m["process"] != new["process"] || m["body"] != old["body"] || m["x"] != expected["MoveXmm"] ||
        m["hits"] != base["hits"] || m["revision"] != 24 || m["cues"] != json!([]) || e["finalRecipient"] != *m {
        return Err(MOTION);
    }
    let action = &effects[0];
    if action["generation"] != new["generation"] || action["tick"] != 3240 || action["delta"] != 10 ||
        action["request"].as_u64().unwrap_or(0) == 0 { return Err("Wrong generation or movement request settled"); }
    Ok(())
}

fn mutate(e: &mut Value,c: &Value) {
    let v = c[1].clone();
    match c[0].as_str().unwrap_or("") {
        "" => (),
        "deadline" => {
            let deadline = e["claim"]["deadlineBits"].clone();
            e["claim"]["admissionBits"] = deadline.clone();
            e["journal"]["rows"][2]["nativePoint"]["bits"] = deadline.clone();
            if v == "both" {
                e["claim"]["retirementBits"] = deadline.clone();
                e["journal"]["rows"][1]["nativePoint"]["bits"] = deadline;
            }
        }
        "reason" => e["retirement"]["reason"] = v,
        "exitKind" => e["lifecycle"]["exitKind"] = v,
        "orders" => for (i,k) in ["exit","start","attempt"].iter().enumerate() { e["lifecycle"][*k] = v[i].clone(); },
        "attempt" => e["lifecycle"]["attempt"] = v,
        "process" => e["lifecycle"]["replacement"] = v,
        "player" => e["new"]["player"] = v,
        "host" => e["retirement"]["host"] = v,
        "retirement" => e["retirement"]["sequence"] = v,
        "cues" => e["baseline"]["cues"] = v,
        "owner" => e["recipient"]["owner"] = v,
        "omitTick" => e["ticks"].as_array_mut().unwrap().retain(|n| *n != v),
        "duplicate" => e["effects"].as_array_mut().unwrap().push(json!({"generation":8,"tick":3240,"delta":-10,"request":v})),
        "generation" => e["effects"][0]["generation"] = v,
        "schema" => e["claim"]["schema"] = v,
        "binding" => e["binding"]["newProcess"] = v,
        "reference" => e["claim"]["retirementRef"] = v,
        "point" => { e["journal"]["rows"][1].as_object_mut().unwrap().remove("nativePoint"); }
        "deadlineBits" => e["claim"]["deadlineBits"] = v,
        "clock" => e["journal"]["rows"][2]["nativePoint"]["clockEpoch"] = v,
        "tick" => e["journal"]["rows"][2]["tick"] = v,
        "finalOwner" => e["finalRecipient"]["owner"] = v,
        _ => panic!("unknown native fixture edit"),
    }
}

// Change all linked copies together so a discrepancy between sources cannot
// accidentally stand in for checking identity type or epoch progression.
fn binding_controls(e: &Value, proof: &str, expected: &Value) {
    let previous = positive(&e["old"]["epoch"]);
    assert!(previous > 1, "need a positive earlier epoch for the regression");
    for epoch in [previous - 1, previous] {
        let mut changed = e.clone();
        changed["new"]["epoch"] = json!(epoch);
        changed["binding"]["newEpoch"] = json!(epoch);
        changed["journal"]["rows"][2]["epoch"] = json!(epoch);
        assert_eq!(verify(&changed, proof, expected), Err(BIND), "non-increasing replacement epoch");
    }
    for invalid in [None, Some(json!(0)), Some(json!("501")), Some(json!(u64::MAX))] {
        let mut changed = e.clone();
        for (pointer, key) in [("/old", "peer"), ("/binding", "oldPeer"),
                               ("/journal/rows/0", "peer"), ("/journal/rows/1", "peer")] {
            let record = changed.pointer_mut(pointer).unwrap().as_object_mut().unwrap();
            assert!(record.remove(key).is_some());
            if let Some(value) = &invalid { record.insert(key.to_owned(), value.clone()); }
        }
        assert_eq!(verify(&changed, proof, expected), Err(BIND), "invalid linked peer {invalid:?}");
    }
}

pub fn replay(spec: &Value, plans: Value, work: &Path) -> Outcome {
    let proof = spec["proof"].as_str().unwrap();
    let plan = &plans["Variants"][proof];
    let c = &spec["change"];
    if spec["mode"] == "dispatch" { return crate::dispatch::check(spec,plan,work); }
    let mut e = read(&work.join("observed-rejoin.json"));
    verify(&e,proof,&plan["expected"]).expect("unmodified rejoin witness");
    if spec["mode"] == "plan" { binding_controls(&e, proof, &plan["expected"]); }
    mutate(&mut e,c);
    verify(&e,proof,&plan["expected"])
}
