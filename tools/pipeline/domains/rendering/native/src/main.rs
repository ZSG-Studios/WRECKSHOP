//! Host-only analysis of immutable rendering evidence. No renderer or game dependencies.
use anyhow::{Context, Result, bail, ensure};
use serde_json::{Value, json};
use std::{collections::HashSet, env, fs, path::Path, thread, time::{Duration, Instant}};

mod display;
mod frames;
mod performance;
mod physics;
mod run_result;
mod strict;
mod timing;

type Check = fn(&str, &Value, &Value, &Path) -> Result<Value>;

macro_rules! suite {
    ($slug:literal, $count:literal, $run:path) => {
        (include_str!(concat!("../../../../../tests/suites/rendering-", $slug, "/suite.json")), $count, $run)
    };
}

fn inventory(name: &str) -> Result<(&'static str, usize, Check)> {
    Ok(match name {
        "rendering-display" => suite!("display", 29, display::run),
        "rendering-performance" => suite!("performance", 29, performance::run),
        "rendering-timing" => suite!("timing", 2, timing::run),
        "rendering-physics" => suite!("physics", 69, physics::run),
        "rendering-frames" => suite!("frames", 4, frames::run),
        "rendering-frame-evidence" => suite!("frame-evidence", 22, frames::synthetic),
        _ => bail!("Unknown rendering suite {name}"),
    })
}

fn admit(work: &Path, id: &str) -> Result<()> {
    let start = Instant::now();
    let marker = work.join(format!("{id}.start"));
    loop {
        ensure!(!work.join("cancel").exists(), "cancelled before {id}");
        if marker.is_file() && fs::read_to_string(&marker)? == id { return Ok(()); }
        ensure!(start.elapsed() < Duration::from_secs(60), "coordinator absent before {id}");
        thread::sleep(Duration::from_millis(5));
    }
}

fn analyze(work: &Path, pin:&str) -> Result<()> {
    let request = fs::read(work.join("request.json"))?;
    ensure!(strict::digest(&request)==pin,"Rendering selection changed before dispatch");
    let req = strict::parse(std::str::from_utf8(&request)?)?;
    if let Some(value)=req["displaySha256"].as_str(){display::pin(value)?;}
    let suite = strict::text(&req, "suite")?;
    let (frozen, count, check) = inventory(suite)?;
    let manifest = strict::parse(frozen)?;
    let root = Path::new("tools/tests/suites").join(suite);
    ensure!(manifest == strict::file(&root.join("suite.json"))?
        && manifest["name"] == suite && manifest["schema"] == 1 && manifest["coordinator"] == "run.lua",
        "Rendering suite changed during dispatch");
    let all = manifest["cases"].as_array().context("missing inventory")?;
    let rows = req["cases"].as_array().context("missing cases")?;
    ensure!(all.len() == count && match strict::text(&req, "scope")? {
        "case" => rows.len() == 1 && all.contains(&rows[0]),
        "suite" => rows == all,
        _ => false,
    }, "Case selection differs from {suite} inventory");
    let inputs = req.get("inputs").cloned().unwrap_or_else(|| json!({}));
    let args = inputs.as_object().context("expected named inputs")?;
    if !matches!(suite, "rendering-frames" | "rendering-timing") {
        ensure!(args.is_empty(), "{suite} takes no external inputs");
    }
    if suite == "rendering-frames" { frames::check_inputs(&inputs, &req)?; }
    let mut ids = HashSet::new();
    for row in rows {
        let id = strict::text(row, "id")?;
        let file = strict::text(row, "file")?;
        ensure!(ids.insert(id) && file == format!("cases/{id}.json"), "duplicate or mismatched {id}");
        admit(work, id)?;
        let case_bytes = fs::read(root.join(file)).with_context(|| format!("{suite}/{id} [{file}]"))?;
        ensure!(strict::digest(&case_bytes) == strict::text(&req["pins"], id)?, "{suite}/{id} [{file}] changed before admission");
        let case = strict::parse(std::str::from_utf8(&case_bytes)?)?;
        let source = strict::text(&case, "source")?;
        ensure!(case["id"] == id && Path::new(source).is_file(), "{suite}/{id} [{file}] missing source");
        let out = work.join(id);
        fs::create_dir(&out)?;
        let mut receipt = json!({"suite":suite, "scope":req["scope"], "id":id, "file":file,
            "source":source, "caseSha256":req["pins"][id], "result":"fail"});
        let result = check(id, &case, &inputs, &out).and_then(|value| {
            ensure!(!value.is_null(), "missing case evidence");
            ensure!(!work.join("cancel").exists(), "cancelled before receipt");
            Ok(value)
        });
        match &result {
            Ok(value) => {
                receipt["result"] = json!("pass");
                receipt["evidence"] = value.clone();
            }
            Err(error) => receipt["error"] = json!(format!("{error:#}")),
        }
        fs::write(out.join("result.json"), serde_json::to_vec_pretty(&receipt)?)?;
        fs::write(out.join("done"), b"closed")?;
        result.with_context(|| format!("{suite}/{id} [{file}] {source}"))?;
    }
    Ok(())
}

fn main() -> Result<()> {
    let mut args = env::args_os().skip(1);
    let input = args.next().context("missing rendering work directory")?;
    if input == "--steady-os-cadence" {
        let binding = args.next().context("missing original cadence binding")?;
        let pin = args.next().and_then(|value| value.into_string().ok())
            .context("missing original cadence binding digest")?;
        let report = args.next().context("missing fresh cadence report path")?;
        ensure!(args.next().is_none(), "unexpected cadence arguments");
        return timing::cadence::write_report(Path::new(&binding), &pin, Path::new(&report));
    }
    if input == "--steady-manifest" {
        let out=args.next().context("missing fresh work directory")?;
        let run=args.next().context("missing steady run directory")?;
        ensure!(args.next().is_none(),"unexpected arguments");
        let manifest=timing::steady_manifest(Path::new(&run))?;
        let file=fs::File::create_new(Path::new(&out).join("timing-manifest.json"))?;
        serde_json::to_writer_pretty(file,&manifest)?;
        return Ok(());
    }
    if input == "--live-frames" || input == "--live-performance" {
        let out=args.next().context("missing fresh work directory")?;
        let out=Path::new(&out);
        let path=args.next().context("missing evidence path")?;
        let path=Path::new(&path);
        let frames=input=="--live-frames";
        let report=if frames{
            let role=args.next().context("missing client role")?;
            frames::role_report(path,role.to_str().context("invalid role")?,out)?
        }else{timing::from_manifest(path)?};
        ensure!(args.next().is_none(),"unexpected arguments");
        let file=fs::File::create_new(out.join("evidence.json"))?;
        serde_json::to_writer_pretty(file,&report)?;
        println!("{report}");
        if frames{
            ensure!(report["status"]=="needs-human-inspection" &&
                report["frameControl"]["status"]!="unavailable","Unresolved frame evidence");
        }else{
            ensure!(report["headlessServer"]["verdict"]=="Pass" && report["normalClient"]["verdict"]=="Pass",
                "Performance gates are incomplete or failed");
        }
        return Ok(());
    }
    if input=="--full-display" || input=="--viewer-display" || input=="--h11-public" {
        let path=args.next().context("missing original public binding")?;
        let pin=args.next().and_then(|s|s.into_string().ok()).context("missing original binding digest")?;
        let destination=args.next().context("missing evidence receipt")?;
        ensure!(args.next().is_none(),"unexpected evidence arguments");
        let bytes=fs::read(path)?;
        ensure!(strict::digest(&bytes)==pin,"Original evidence binding changed");
        let binding=strict::parse(std::str::from_utf8(&bytes)?)?;
        // Both name a live run by hand; a run that did not pass is refused.
        if input=="--h11-public"{run_result::h11(&binding)?;}
        if input=="--viewer-display"{run_result::viewer(&binding)?;}
        let report=if input=="--h11-public"{physics::public(&binding)?}
            else {display::review(&binding,input=="--full-display")?};
        serde_json::to_writer_pretty(fs::File::create_new(destination)?,&report)?;
        return Ok(());
    }
    let pin=args.next().and_then(|s|s.into_string().ok()).context("missing selection digest")?;
    ensure!(args.next().is_none(), "unexpected rendering arguments");
    analyze(Path::new(&input),&pin)
}
