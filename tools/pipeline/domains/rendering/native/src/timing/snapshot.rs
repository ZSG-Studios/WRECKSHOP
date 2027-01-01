//! One closed run per invocation. Reuse observations, never a case verdict.
use super::{check_manifest, grades, prepare, spec};
use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};
use std::{cell::OnceCell, fs, path::{Path, PathBuf}, time::SystemTime};

struct Input {
    path: PathBuf,
    size: u64,
    modified: SystemTime,
    digest: String,
}

impl Input {
    fn read(path: &Path) -> Result<(Self, String)> {
        let meta = fs::metadata(path).with_context(|| format!("Unavailable PF1 input {}", path.display()))?;
        ensure!(meta.is_file(), "Expected a PF1 input file.");
        let bytes = fs::read(path)?;
        let pin = Self {
            path: path.to_owned(), size: meta.len(), modified: meta.modified()?,
            digest: crate::strict::digest(&bytes),
        };
        ensure!(bytes.len() as u64 == pin.size, "PF1 input changed during capture review.");
        pin.check_metadata()?;
        Ok((pin, String::from_utf8(bytes)?))
    }

    fn check_metadata(&self) -> Result<()> {
        let meta = fs::metadata(&self.path)?;
        ensure!(meta.is_file() && meta.len() == self.size && meta.modified()? == self.modified,
            "PF1 input changed during capture review.");
        Ok(())
    }

    fn check(&self) -> Result<()> {
        self.check_metadata()?;
        let bytes = fs::read(&self.path)?;
        self.check_metadata()?;
        ensure!(bytes.len() as u64 == self.size && crate::strict::digest(&bytes) == self.digest,
            "PF1 input bytes changed during capture review.");
        Ok(())
    }
}

/// The failed-run case starts the ManifestPath reader here.
pub(crate) fn opens(path: &Path) -> Result<()> {
    Snapshot::open(path).map(drop)
}

pub(crate) fn check_cached_input_control(work: &Path) -> Result<()> {
    use std::io::Write;

    let path = work.join("pf1-cached-input-control.txt");
    fs::OpenOptions::new().write(true).create_new(true).open(&path)?.write_all(b"before")?;
    let (input, text) = Input::read(&path)?;
    ensure!(text == "before", "Original PF1 input control differs.");
    input.check()?;

    fs::write(&path, b"mutate")?;
    fs::OpenOptions::new().write(true).open(&path)?.set_modified(input.modified)?;
    input.check_metadata()?;
    match input.check() {
        Ok(()) => anyhow::bail!("Changed PF1 bytes accepted with original file metadata."),
        Err(error) => ensure!(error.to_string() == "PF1 input bytes changed during capture review.",
            "Unexpected PF1 input refusal: {error}"),
    }
    Ok(())
}

struct Snapshot {
    source: Input,
    manifest: Value,
    captures: Vec<Option<Input>>,
    observations: Vec<Value>,
}

impl Snapshot {
    fn open(path: &Path) -> Result<Self> {
        let (source, text) = Input::read(path)?;
        let manifest = crate::strict::parse(text.trim_start_matches('\u{feff}'))?;
        check_manifest(&manifest)?;
        crate::run_result::manifest(&manifest)?;
        let mut captures = vec![];
        let mut observations = vec![];
        for index in 0..3 {
            // As in live-performance, relative capture paths use the launcher's repository root.
            let file = spec(&manifest, index)["path"].as_str().context("Missing capture path.")?;
            match Input::read(Path::new(file)) {
                Ok((pin, wire)) => {
                    observations.push(prepare(&manifest, index, &wire));
                    captures.push(Some(pin));
                }
                Err(err) if err.downcast_ref::<std::io::Error>()
                    .is_some_and(|cause| cause.kind() == std::io::ErrorKind::NotFound) => {
                    observations.push(json!({"process":spec(&manifest,index)["process"],
                        "verdict":"Unavailable","reason":"Original PF1 capture is absent."}));
                    captures.push(None);
                }
                Err(err) => return Err(err),
            }
        }
        Ok(Self { source, manifest, captures, observations })
    }

    fn grade(&self, id: &str, selected: &[usize], work: &Path) -> Result<Value> {
        self.source.check()?;
        let mut pins = Vec::new();
        let mut problems = Vec::new();
        let mut evidence = Vec::new();
        for (index, pin) in self.captures.iter().enumerate() {
            let row = &self.observations[index];
            if let Some(pin) = pin {
                pin.check()?;
                pins.push(json!({"process":row["process"],"bytes":pin.size,"sha256":pin.digest}));
            } else {
                pins.push(json!({"process":row["process"],"status":"Unavailable"}));
            }
            if row["verdict"] != "Ready" {
                problems.push(format!("Process {} {}. {}", row["process"], row["verdict"], row["reason"]));
            }
        }
        // Any missing samples or contradictory evidence invalidate the matched run,
        // even for a focused case. Pure timing thresholds apply only to the selected roles.
        if problems.is_empty() {
            for &index in selected {
                let mut role = self.observations[index].clone();
                grades::finish(&mut role, index == 0, self.manifest["clientProfile"] == "target")?;
                if role["verdict"] != "Pass" {
                    problems.push(format!("Process {} {}. {}", role["process"], role["verdict"], role["reason"]));
                }
                evidence.push(role);
            }
        } else {
            evidence.extend(self.observations.iter().cloned());
        }
        let result = json!({
            "label":id, "runId":self.manifest["runId"], "sessionId":self.manifest["sessionId"],
            "scope":self.manifest["scope"], "clientProfile":self.manifest["clientProfile"],
            "manifestSha256":self.source.digest, "captures":pins, "processes":evidence,
            "outsideStageOne":super::outside_stage_one()
        });
        // Preserve detailed negative evidence even when the outer coordinator reports failure.
        let file = fs::OpenOptions::new().write(true).create_new(true).open(work.join("timing-evidence.json"))?;
        serde_json::to_writer_pretty(file, &result)?;
        ensure!(problems.is_empty(), "{}", problems.join(" "));
        Ok(result)
    }
}

thread_local! { static RUN: OnceCell<Snapshot> = const { OnceCell::new() }; }

pub(super) fn review(path: &Path, id: &str, selected: &[usize], work: &Path) -> Result<Value> {
    RUN.with(|cache| {
        if cache.get().is_none() {
            cache.set(Snapshot::open(path)?).map_err(|_| anyhow::anyhow!("Duplicate PF1 initialization."))?;
        }
        let run = cache.get().context("Missing PF1 capture observations.")?;
        ensure!(run.source.path == path, "ManifestPath changed between timing cases.");
        run.grade(id, selected, work)
    })
}
