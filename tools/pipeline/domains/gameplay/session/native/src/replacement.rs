use super::{clock, json, Outcome, Value};
use std::{fs, io::Write, path::Path};

const EXPIRY: &str = "do not prove replacement before expiry";

fn field<'a>(text: &'a str, key: &str) -> Option<&'a str> {
    let mut values = text.split_ascii_whitespace().filter_map(|v| v.split_once('='))
        .filter(|(k,_)| *k == key).map(|(_,v)| v);
    let first = values.next()?;
    values.next().is_none().then_some(first)
}

fn dimension(raw: &str) -> Option<u32> {
    if raw.starts_with('0') || !raw.bytes().all(|b| b.is_ascii_digit()) { return None; }
    raw.parse().ok()
}

fn viewport(extraction: &str) -> Option<(u32, u32)> {
    if extraction.matches(" viewport=").count() != 1 { return None; }
    let (_, rest) = extraction.split_once(" viewport=Some([")?;
    let (size, _) = rest.split_once("]) ")?;
    let (width, height) = size.split_once(", ")?;
    Some((dimension(width)?, dimension(height)?))
}

fn frame_matches(extraction: &str, readback: &str, lines: &[String]) -> bool {
    let Some((width, height)) = viewport(extraction) else { return false; };
    if field(readback, "width").and_then(dimension) != Some(width)
        || field(readback, "height").and_then(dimension) != Some(height) {
        return false;
    }
    // A later extraction for another frame is legal. The matched frame and
    // movement readback must remain unique even after the first match.
    let mut frames = std::collections::HashSet::new();
    let mut readbacks = 0;
    for line in lines {
        if line.starts_with("client_render_extraction ") && field(line, "screen") == Some("Movement") {
            let Some(frame) = field(line, "bevy_frame") else { return false; };
            if !frames.insert(frame) { return false; }
        }
        if line.starts_with("client_frame_readback ") && field(line, "kind") == Some("movement") {
            readbacks += 1;
        }
    }
    readbacks == 1
}

fn admission_clock(old: &Value, fresh: &Value) -> Result<(u64, u64), &'static str> {
    let instance = old["clockInstance"].as_u64().ok_or("clock differs")?;
    let epoch = old["clockEpoch"].as_u64().ok_or("clock differs")?;
    for row in [&old["nativePoint"], fresh] {
        if instance == 0 || epoch == 0 || row["clockInstance"].as_u64() != Some(instance)
            || row["clockEpoch"].as_u64() != Some(epoch) {
            return Err("clock differs");
        }
    }
    Ok((instance, epoch))
}

#[derive(Default)]
struct ReaderClock {
    ticks: u64,
    first: Vec<(&'static str,u64)>,
}

impl ReaderClock {
    fn mark(&mut self, name: &'static str) {
        if !self.first.iter().any(|(key,_)| *key == name) { self.first.push((name,self.ticks)); }
    }
}

fn presentation(header: &Value, lines: &[String], clock: &mut ReaderClock) -> Outcome {
    // Synthetic 1000 Hz reader clock, advanced only on a source read.
    clock.ticks += 100;
    if header.is_null() { return Err("pending"); }
    if header["kind"] != "capture" || header["process"] != 103 || header["runId"] != 77 ||
       header["sessionId"] != 77 || header["schemaVersion"] != 1 || header["role"] != "client" {
        return Err("producer identity mismatch");
    }
    clock.mark("headerRead");
    clock.ticks += 100;
    let first = lines.first().ok_or("pending")?;
    if !first.starts_with("client_observation ") || field(first,"baseline") != Some("true") ||
        field(first,"tick") != Some("81") || field(first,"epoch") != Some("21") { return Err("baseline differs"); }
    clock.mark("baselineRead");
    let extraction = lines.get(1).ok_or("pending")?;
    let readback = lines.get(2).ok_or("pending")?;
    if !extraction.starts_with("client_render_extraction ") || !readback.starts_with("client_frame_readback ") ||
       field(extraction,"epoch") != Some("Some(21)") || field(extraction,"bevy_frame") != Some("42") ||
       field(readback,"bevy_frame") != field(extraction,"bevy_frame") || field(readback,"kind") != Some("movement") ||
       !frame_matches(extraction, readback, lines) ||
       [extraction,readback].iter().any(|line| field(line,"confirmed_tick") != Some("Some(81)") ||
           field(line,"screen") != Some("Movement") || field(line,"cue_id") != Some("None")) {
        return Err("does not match its extraction");
    }
    clock.mark("frameJoined");
    Ok(())
}

fn authority(rows: &[Value], terminal: bool) -> Outcome {
    let header = &rows[0];
    if header["kind"] != "authorityCapture" || header["schemaVersion"] != 1 ||
       header["process"] != 101 || header["sessionId"] != 77 || header["runId"] != 77 {
        return Err("producer identity mismatch");
    }
    let mut closed = false;
    for (i,row) in rows.iter().enumerate().skip(1) {
        if row["kind"] == "end" {
            if i + 1 != rows.len() || row["complete"] != true || row["stopComplete"] != true ||
               row["written"] != i-1 || row["attempted"] != i-1 || row["droppedRecords"] != 0 ||
               row["incompleteTicks"] != 0 || row["workerTelemetryDrops"] != 0 ||
               rows[i-1]["kind"] != "hostStop" || rows[i-1]["appExitCode"] != 0 ||
               row["lastTick"] != rows[i-1]["tick"] { return Err("Incomplete replacement authority producer"); }
            closed = true;
        } else if row["sequence"] != i { return Err("sequence gap"); }
    }
    if terminal && !closed || rows.len() < 4 { return Err("presentation"); }
    let (old, retire, fresh) = (&rows[1], &rows[2], &rows[3]);
    if old["kind"] != "admittedPeer" || old["player"] != 40 || old["peer"] != 501 || old["epoch"] != 19 ||
       retire["kind"] != "retiredPeer" || retire["peer"] != old["peer"] || retire["epoch"] != old["epoch"] ||
       retire["reason"] != "replacement" || retire["player"] != old["player"] ||
       fresh["kind"] != "admittedPeer" || fresh["epoch"] != 21 || fresh["player"] != old["player"] ||
       fresh["peer"] != 502 || fresh["tick"] != 81 || retire["tick"] != 80 ||
       retire["elapsedNs"] != 700 || fresh["elapsedNs"].as_u64().ok_or(EXPIRY)? < 700 {
        return Err(EXPIRY);
    }
    let (snap, r, a) = (&retire["nativeSnapshot"], &retire["nativePoint"], &fresh["nativePoint"]);
    if snap["deadlineBits"].is_null() || r.is_null() || a.is_null() { return Err("presentation"); }
    if !retire["oldExpiryNs"].is_null() { return Err("before expiry"); }
    let points = [snap["deadlineBits"].clone(), r["bits"].clone(), a["bits"].clone()];
    let sequence = retire["sequence"].as_u64().ok_or("reference differs")?;
    match clock::before(snap, r, a, sequence, admission_clock(old, fresh)?, &points) {
        Err("before expiry") if fresh["nativePoint"]["bits"] == snap["deadlineBits"] => Err(EXPIRY),
        result => result,
    }
}

// A final unterminated line is still being produced. Read only complete events.
fn observed(path: &Path) -> Vec<Value> {
    let content = fs::read_to_string(path).unwrap();
    content.split_inclusive('\n').filter(|line| line.ends_with('\n'))
        .map(|line| serde_json::from_str(line).expect("complete authority row")).collect()
}

// Keep the extra controls local to the matching positive selectors.
fn frame_controls(header: &Value, lines: &[String]) {
    let reject = |rows: &[String]| {
        let mut clock = ReaderClock::default();
        assert_eq!(presentation(header, rows, &mut clock), Err("does not match its extraction"));
        assert!(!clock.first.iter().any(|(label, _)| *label == "frameJoined"));
    };
    for (index, from, to) in [
        (1usize, "viewport=Some([800, 600])", "viewport=Some([799, 600])"),
        (1, "viewport=Some([800, 600])", "viewport=None"),
        (2, "height=600", "height=601"),
        (2, "width=800", "width=0"),
    ] {
        let mut changed = lines.to_vec();
        changed[index] = changed[index].replace(from, to);
        reject(&changed);
    }
    for index in [1usize, 2] {
        let mut repeated = lines.to_vec();
        repeated.push(lines[index].clone());
        reject(&repeated);
    }
    let mut other = lines.to_vec();
    other[1] = lines[1].replace("[800, 600]", "[1280, 720]");
    other[2] = lines[2].replace("width=800 height=600", "width=1280 height=720");
    other.push(other[1].replace("bevy_frame=42", "bevy_frame=43"));
    assert_eq!(presentation(header, &other, &mut ReaderClock::default()), Ok(()));
}

fn clock_controls(rows: &[Value]) {
    for (index, key) in [(1usize, "clockInstance"), (1, "clockEpoch"), (3, "clockEpoch")] {
        let mut changed = rows.to_vec();
        changed[index][key] = json!(17);
        assert_eq!(authority(&changed, true), Err("clock differs"));
    }
    // Changing the complete clock domain together must still be accepted.
    let mut shifted = rows.to_vec();
    for (i, name) in [(1usize, "nativePoint"), (2, "nativeSnapshot"), (2, "nativePoint"), (3, "nativePoint")] {
        shifted[i][name]["clockInstance"] = json!(17);
        shifted[i][name]["clockEpoch"] = json!(23);
    }
    for i in [1usize, 3] {
        shifted[i]["clockInstance"] = json!(17);
        shifted[i]["clockEpoch"] = json!(23);
    }
    assert_eq!(authority(&shifted, true), Ok(()));
    shifted[1]["nativePoint"]["clockInstance"] = json!(19);
    assert_eq!(authority(&shifted, true), Err("clock differs"));
}

pub fn replay(spec: &Value, mut f: Value, work: &Path) -> Outcome {
    let c = &spec["change"];
    let op = c[0].as_str().unwrap_or("");
    let mut lines: Vec<String> = serde_json::from_value(f["client"].take()).unwrap();
    match op {
        "no-header" => f["header"] = Value::Null,
        "no-frame" => lines.truncate(2),
        "header-only" => lines.clear(),
        "frame" => lines[2] = lines[2].replace("bevy_frame=42",&format!("bevy_frame={}", c[1])),
        "epoch" => lines[1] = lines[1].replace("epoch=Some(21)",&format!("epoch=Some({})", c[1])),
        "no-deadline" => {
            f["host"][2]["nativeSnapshot"]["deadlineBits"] = Value::Null;
            f["host"][2]["oldExpiryNs"] = json!(950);
        }
        "omit-point" => f["host"][c[1].as_u64().unwrap() as usize].as_object_mut().unwrap().remove("nativePoint").map(drop).unwrap(),
        "incomplete" => f["host"].as_array_mut().unwrap().push(json!({"kind":"end","complete":false,"attempted":4,"written":3,"droppedRecords":1})),
        "partial" | "append" | "closed" | "" => (),
        key if key.starts_with('/') => *f.pointer_mut(key).expect("mutation subject") = c[1].clone(),
        _ => panic!("unknown observation mutation"),
    }
    let mut reader = ReaderClock::default();
    let presented = presentation(&f["header"], &lines, &mut reader);
    if spec["events"] != "unchecked" {
        let names = reader.first.iter().map(|(name,_)| *name).collect::<Vec<_>>();
        assert_eq!(names.join("|"),spec["events"].as_str().unwrap());
        for &(key,tick) in &reader.first { assert_eq!(tick,if key=="headerRead" {100} else {200}); }
        if spec["id"] == "timing-accepted" {
            let initial = reader.first.clone();
            presentation(&f["header"], &lines, &mut reader)?;
            assert_eq!(reader.first,initial);
        }
        fs::write(work.join("timing.json"),json!({"ticksPerSecond":1000,"observations":reader.first}).to_string()).unwrap();
    }
    presented?;
    if spec["id"] == "concurrent-matched-observations" {
        frame_controls(&f["header"], &lines);
    }
    let path = work.join("authority.jsonl");
    let mut file = fs::File::create_new(&path).unwrap();
    for (i,row) in f["host"].as_array().unwrap().iter().enumerate() {
        if i == 3 && matches!(op,"partial" | "append") {
            let text = row.to_string();
            write!(file,"{}", &text[..24]).unwrap();
            let incomplete = authority(&observed(&path),false);
            assert_eq!(incomplete,Err("presentation"));
            if op == "partial" { return incomplete; }
            writeln!(file,"{}", &text[24..]).unwrap();
        } else { writeln!(file,"{row}").unwrap(); }
    }
    let rows = observed(&path);
    authority(&rows,false)?;
    assert_eq!(rows[3]["elapsedNs"],750);
    if op == "closed" {
        assert_eq!(authority(&rows,true),Err("presentation"));
        writeln!(file,"{}",json!({"kind":"hostStop","sequence":4,"tick":90,"appExitCode":0})).unwrap();
        writeln!(file,"{}",json!({"kind":"end","complete":true,"stopComplete":true,"written":4,
            "attempted":4,"droppedRecords":0,"incompleteTicks":0,"workerTelemetryDrops":0,"lastTick":90})).unwrap();
        let mut closed = observed(&path);
        authority(&closed,true)?;
        assert!(closed.starts_with(&rows), "admission evidence changed on closure");
        clock_controls(&closed);
        let domain = admission_clock(&rows[1], &rows[3])?;
        let sequence = rows[2]["sequence"].as_u64().ok_or("reference differs")?;
        let points = [rows[2]["nativeSnapshot"]["deadlineBits"].clone(),rows[2]["nativePoint"]["bits"].clone(),rows[3]["nativePoint"]["bits"].clone()];
        closed[3]["nativePoint"]["bits"] = json!("4023000000000000");
        assert_eq!(clock::before(&closed[2]["nativeSnapshot"], &closed[2]["nativePoint"],
            &closed[3]["nativePoint"], sequence, domain, &points),Err("Claim substitutes exact bits under a journal reference"));
    }
    Ok(())
}
