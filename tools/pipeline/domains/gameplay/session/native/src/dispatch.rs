//! Join actual log order before checking the exclusive target cutoff.
use super::{Outcome, Value};
use std::{collections::BTreeMap, fs, path::Path};

const STALE: &str = "Rejoin input does not cite the latest preceding confirmation";
const OFFERS: &str = "Rejoin BReplacement input does not match confirmed scripted action 3220";
const INVENTORY: &str = "Rejoin BReplacement input inventory differs";
const AMBIGUOUS: &str = "Missing or ambiguous rejoin original contact acknowledgement";
const LATE: &str = "Validated worker contact does not follow physical begin";
const BEGIN: &str = "Original rejoin cue lacks its earlier physical begin and validated acknowledgement";

fn inputs(log: &str, epoch: u64, script: &Value) -> Outcome {
    let mut last = None;
    let mut time = 0;
    let mut observed = Vec::new();
    let mut viewed = false;
    for line in log.lines() {
        let mut words = line.split_whitespace();
        let event = words.next().expect("event kind");
        let mut fields = BTreeMap::new();
        for word in words {
            if let Some((name,v)) = word.split_once('=') {
                assert!(fields.insert(name,v).is_none(), "duplicate event field");
            }
        }
        let n = |key: &str| fields[key].parse::<u64>().expect("numeric event field");
        assert_eq!(n("epoch"), epoch);
        assert!(n("local_us") > time);
        time = n("local_us");
        match event {
            "client_observation" => {
                let tick = n("tick");
                assert_eq!(n("body_id"),9);
                assert_eq!(fields["baseline"], if last.is_none() { "true" } else { "false" });
                assert!(last.is_none_or(|t| tick > t));
                last = Some(tick);
            }
            "client_view" => {
                assert_eq!(Some(n("tick")),last);
                assert_eq!(fields["phase"],"movement");
                viewed = true;
            }
            "client_input" => {
                let confirmed = n("confirmed_tick");
                if last != Some(confirmed) { return Err(STALE); }
                assert!(viewed && n("sequence") as usize == observed.len() + 1);
                observed.push((confirmed,n("target_tick"),fields["action"]));
            }
            _ => panic!("unexpected event"),
        }
    }
    let blocks = script.as_array().expect("script blocks");
    if observed.len() != blocks.len() { return Err(INVENTORY); }
    for ((confirmation,target,action),block) in observed.iter().zip(blocks) {
        let authored = 3000 + block["Tick"].as_u64().unwrap();
        if *target != authored || block["Action"] != *action || !(authored-6..authored).contains(confirmation) {
            return Err(OFFERS);
        }
    }
    Ok(())
}

fn contact(rows: &[Value]) -> Result<(u64,u64), &'static str> {
    let cue = rows.iter().find(|r|r["kind"]=="committedCue").ok_or(AMBIGUOUS)?;
    let matches: Vec<_> = rows.iter().filter(|r| r["kind"]=="validatedWorkerReply" && r["contactAck"] == true
        && r["contact"]["cueId"]==cue["id"] && r["tick"]==cue["tick"] && r["contact"]["bodyId"]==9).collect();
    if matches.len()!=1 { return Err(AMBIGUOUS); }
    let ack = matches[0];
    let origin = ack["contact"]["beginTick"].as_u64().ok_or(BEGIN)?;
    if origin >= cue["tick"].as_u64().ok_or(BEGIN)? { return Err(LATE); }
    let commits: Vec<_> = rows.iter().filter(|r|r["kind"]=="laneCommit" && r["tick"]==origin &&
        r["snapshot"]["bodyId"]==9 && r["began"]==true).collect();
    if commits.len()!=1 || origin <= 3001 || ack["requestId"].as_u64().unwrap_or(0)==0 ||
        ack["incarnation"].as_u64().unwrap_or(0)==0 || ack["direction"]!=1 { return Err(BEGIN); }
    let seq = commits[0]["sequence"].as_u64().ok_or(BEGIN)?;
    let reply = ack["sequence"].as_u64().ok_or(BEGIN)?;
    if seq >= reply || reply >= cue["sequence"].as_u64().ok_or(BEGIN)? { return Err(BEGIN); }
    Ok((seq,reply))
}

pub fn check(spec:&Value,plan:&Value,work:&Path) -> Outcome {
    let c = &spec["change"];
    if c[0]=="contact" {
        let rows = spec["rows"].as_array().unwrap();
        assert_eq!(contact(rows),Ok((10,11)));
        let mut bad = rows.clone();
        bad.push(rows[1].clone());
        assert_eq!(contact(&bad),Err(AMBIGUOUS));
        bad.retain(|r|r["kind"]!="validatedWorkerReply");
        assert_eq!(contact(&bad),Err(AMBIGUOUS));
        bad = rows.clone();
        bad[1]["contact"]["beginTick"] = c[2].clone();
        assert_eq!(contact(&bad),Err(LATE));
        bad[1]["contact"]["beginTick"] = c[1].clone();
        bad[0]["began"] = Value::Bool(false);
        assert_eq!(contact(&bad),Err(BEGIN));
        return Ok(());
    }
    let lines: Vec<String> = serde_json::from_value(spec["lines"].clone()).unwrap();
    let path = work.join("recipient.log");
    fs::write(&path,lines.join("\n")+"\n").unwrap();
    let log = fs::read_to_string(&path).unwrap();
    if c[0]=="latest" {
        let inventory = Value::Array(vec![plan["scripts"]["BOriginal"][0].clone()]);
        inputs(&log,21,&inventory)?;
        let stale = log.replace(&format!("confirmed_tick={}",c[1]),&format!("confirmed_tick={}",c[2]));
        assert_eq!(inputs(&stale,21,&inventory), Err(STALE));
        return Ok(());
    }
    assert!(c[0] == "confirmation" || c[0] == "omitMove");
    assert!(log.contains(&format!("confirmed_tick={} target_tick=3220",c[1])));
    inputs(&log,22,&plan["scripts"]["BReplacement"])
}
