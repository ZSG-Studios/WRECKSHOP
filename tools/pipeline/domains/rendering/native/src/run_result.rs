//! A live run's data counts only when its final launcher result is a pass.
use crate::strict::{self, text};
use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};
use std::{ffi::OsStr, fs, path::{Path, PathBuf}, process::Command};

fn read(path: &Path) -> Result<(Value, String)> {
    let bytes = fs::read(path).with_context(|| format!("Missing launcher record {}", path.display()))?;
    let value = strict::parse(std::str::from_utf8(&bytes)?.trim_start_matches('\u{feff}'))?;
    Ok((value, strict::digest(&bytes)))
}

fn passed_launcher(dir: &Path, result: &Value) -> Result<Value> {
    ensure!(result["launcher"] == "launcher.json" && result["exitCode"] == 0 && result["result"] == "pass",
        "The run did not pass.");
    let (launcher, sha) = read(&dir.join("launcher.json"))?;
    ensure!(result["launcherSha256"].as_str().is_some_and(|pin| pin.eq_ignore_ascii_case(&sha)),
        "The launcher manifest differs from the run result.");
    Ok(launcher)
}

/// The check `live-normalize` makes: `result.json` passed and pins `launcher.json`.
pub(crate) fn passed(dir: &Path) -> Result<Value> {
    let (result, _) = read(&dir.join("result.json"))?;
    passed_launcher(dir, &result)
}

fn released_launcher(dir: &Path, result: &Value) -> Result<Value> {
    let launcher = passed_launcher(dir, result)?;
    ensure!(launcher["command"] == "live-session" && launcher["result"] == "pass" && launcher["released"] == true,
        "The launcher record is not a released, passed session.");
    Ok(launcher)
}

/// A portable session also records its own pass and release. Return its
/// launcher with the digest of the same result bytes used for admission.
pub(crate) fn passed_session(dir: &Path) -> Result<(Value, String)> {
    let (result, sha) = read(&dir.join("result.json"))?;
    Ok((released_launcher(dir, &result)?, sha))
}

/// A hand-written binding or manifest names its run's `result.json` and digest.
pub(crate) fn bound(reference: &Value) -> Result<(PathBuf, Value)> {
    ensure!(reference.is_object(), "The evidence names no launcher result.");
    let file = Path::new(text(reference, "Path")?);
    let (result, sha) = read(file)?;
    ensure!(file.file_name().is_some_and(|name| name == "result.json")
        && text(reference, "Sha256")?.eq_ignore_ascii_case(&sha), "The named launcher result differs.");
    let dir = fs::canonicalize(file.parent().context("The launcher result has no run folder.")?)?;
    let launcher = released_launcher(&dir, &result)?;
    Ok((dir, launcher))
}

/// A named capture lies in that run folder. A client capture may be absent.
pub(crate) fn inside(dir: &Path, file: &str) -> Result<()> {
    let parent = Path::new(file).parent().context("A named source has no folder.")?;
    ensure!(fs::canonicalize(parent).is_ok_and(|p| p.starts_with(dir)),
        "A named source is outside the passed run.");
    Ok(())
}

/// The three captures of a timing manifest lie in the passed run it names.
pub(crate) fn manifest(manifest: &Value) -> Result<()> {
    let (dir, _) = bound(&manifest["launcherResult"])?;
    for role in [&manifest["authority"], &manifest["clients"][0], &manifest["clients"][1]] {
        inside(&dir, text(role, "path")?)?;
    }
    Ok(())
}

pub(crate) fn h11(binding: &Value) -> Result<()> {
    let (dir, _) = bound(&binding["LauncherResult"])?;
    for name in ["Update", "Authority", "Client", "Extraction"] {
        inside(&dir, text(&binding["Sources"][name], "Path")?)?;
    }
    Ok(())
}

pub(crate) fn viewer(binding: &Value) -> Result<()> {
    let (_, launcher) = bound(&binding["LauncherResult"])?;
    ensure!(!launcher["sessionId"].is_null() && launcher["sessionId"] == binding["Binding"]["SessionId"],
        "The viewer binding belongs to another session.");
    Ok(())
}

/// Starts this analyzer on a hand-written binding, as the launcher adapter does.
/// Returns its refusal, or "" when it exits clean.
fn started(flag: &str, dir: &Path, binding: &Value) -> Result<String> {
    let bytes = serde_json::to_vec(binding)?;
    let file = dir.join("binding.json");
    fs::write(&file, &bytes)?;
    let digest = strict::digest(&bytes);
    let receipt = dir.join("public.json");
    let output = Command::new(std::env::current_exe()?)
        .args([OsStr::new(flag), file.as_os_str(), OsStr::new(&digest), receipt.as_os_str()])
        .env_remove("RUST_BACKTRACE")
        .env_remove("RUST_LIB_BACKTRACE")
        .output()?;
    if output.status.success() {
        return Ok(String::new());
    }
    let error = String::from_utf8(output.stderr)?;
    Ok(error.trim().strip_prefix("Error: ").unwrap_or(error.trim()).to_owned())
}

/// One reader per case, entered where its caller enters it: a passed run gets
/// through, a failed one and a run without its result are refused.
pub(crate) fn exercise(id: &str, work: &Path) -> Result<Value> {
    let subject = Path::new("experiences/movement/multiplayer").join("r");
    let dir = work.join(".data/validation").join(subject);
    fs::create_dir_all(&dir)?;
    let launcher = serde_json::to_vec(&json!({"command":"live-session","result":"pass","released":true,
        "sessionId":7}))?;
    fs::write(dir.join("launcher.json"), &launcher)?;
    let receipt = |result: &str, code: i32| -> Result<Value> {
        let bytes = serde_json::to_vec(&json!({"launcher":"launcher.json",
            "launcherSha256":strict::digest(&launcher),"result":result,"exitCode":code}))?;
        fs::write(dir.join("result.json"), &bytes)?;
        Ok(json!({"Path":dir.join("result.json").to_str().context("Invalid fixture path")?,
            "Sha256":strict::digest(&bytes)}))
    };
    let source = dir.join("a.log").to_str().context("Invalid fixture path")?.to_owned();
    let refusal = |outcome: Result<()>| outcome.err().map(|error| format!("{error:#}")).unwrap_or_default();
    // One error text for each route of the reader, or "" when it got past every check.
    let read_with = |reference: &Value| -> Result<Vec<String>> {
        Ok(match id {
            "steady" => vec![refusal(crate::timing::steady_manifest(&dir).map(drop))],
            "h11" => vec![started("--h11-public", &dir, &json!({"LauncherResult":reference,
                "Sources":{"Update":{"Path":source},"Authority":{"Path":source},
                    "Client":{"Path":source},"Extraction":{"Path":source}}}))?],
            "viewer" => vec![started("--viewer-display", &dir,
                &json!({"LauncherResult":reference,"Binding":{"SessionId":7}}))?],
            "timing" => {
                let role = |process: u64| json!({"path":source,"process":process,"startNs":15_000_000_000_u64,
                    "epoch":1,"inputSamples":1,"qualityProfile":1});
                let file = dir.join("timing.json");
                fs::write(&file, serde_json::to_vec(&json!({"schemaVersion":1,"scope":"windows-live",
                    "clientProfile":"minimum","runId":7,"sessionId":7,"evidence":{},
                    "launcherResult":reference,"authority":role(1),"clients":[role(2), role(3)]}))?)?;
                // live-performance with a manifest, then the rendering-timing ManifestPath.
                vec![refusal(crate::timing::from_manifest(&file).map(drop)),
                    refusal(crate::timing::snapshot::opens(&file))]
            }
            "frames" => {
                let report = crate::frames::role_report(&dir, "A", work)?;
                vec![report["reason"].as_str().unwrap_or_default().to_owned()]
            }
            _ => anyhow::bail!("Unknown failed-run reader {id}."),
        })
    };
    let passing = read_with(&receipt("pass", 0)?)?;
    ensure!(passing.iter().all(|text| !text.contains("The run did not pass.")
        && !text.contains("Missing launcher record")), "{id} refused a passed run: {passing:?}");
    let failed_reference = receipt("fail", 1)?;
    let failed = read_with(&failed_reference)?;
    ensure!(failed.iter().all(|text| text == "The run did not pass."),
        "{id} accepted a failed run: {failed:?}");
    fs::remove_file(dir.join("result.json"))?;
    let missing = read_with(&failed_reference)?;
    ensure!(missing.iter().all(|text| text.starts_with("Missing launcher record ")),
        "{id} accepted a run without its result: {missing:?}");
    Ok(json!({"reader":id, "failed":failed, "missing":missing}))
}
