use crate::{
    Result,
    desk::{Pair, Side},
};
use serde::{Serialize, de::DeserializeOwned};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::{
    collections::BTreeMap,
    fs::{self, File, OpenOptions},
    io::{Read, Write},
    path::{Path, PathBuf},
    time::{SystemTime, UNIX_EPOCH},
};

#[path = "issue_pages.rs"]
mod issue_pages;
pub(crate) use issue_pages::{check as check_issue_pages, generate as generate_issue_index};

pub(crate) fn issue_phase(root: &Path, id: &str, phase: &str, baseline: Option<&str>) -> Result<Value> {
    issue_pages::issue_phase(root, id, phase, baseline)
}

pub(crate) fn watch_inputs(root: &Path, id: &str) -> Result<(String, bool, bool, bool)> {
    issue_pages::watch_inputs(root, id)
}

pub(crate) fn archive_inputs(
    root: &Path,
) -> Result<BTreeMap<String, ([String; 4], Option<String>, Vec<String>)>> {
    Ok(issue_pages::load_all(root)?.into_iter()
        .map(|(id, issue)| (id, issue_pages::into_archive_input(issue)))
        .collect())
}

pub const BOX: &str = ".data/team/Main";
const QUEUE: &str = ".data/team/Queue.md";
const ROSTER: &str = ".data/team/Sessions.md";
const REGISTER: &str = "markdowns/issues.md";

fn hex(bytes: &[u8]) -> String {
    use std::fmt::Write;
    let mut s = String::with_capacity(bytes.len() * 2);
    for b in bytes {
        write!(s, "{b:02X}").unwrap();
    }
    s
}

pub fn digest(bytes: &[u8]) -> String {
    hex(&Sha256::digest(bytes))
}

pub fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_millis() as u64
}

fn linked(meta: &fs::Metadata) -> bool {
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        meta.file_attributes() & 0x400 != 0
    }
    #[cfg(not(windows))]
    meta.file_type().is_symlink()
}

fn problem(path: &Path, e: std::io::Error) -> String {
    format!("{}: {e}", path.display())
}

fn valid_part(s: &str) -> bool {
    let base = s.split('.').next().unwrap_or("").to_ascii_uppercase();
    !s.is_empty()
        && s.len() <= 240
        && !s.ends_with([' ', '.'])
        && !s.contains(['\\', ':', '<', '>', '"', '|', '?', '*', '~'])
        && !s.chars().any(char::is_control)
        && !matches!(base.as_str(), "AUX" | "NUL" | "CON" | "PRN")
        && !(base.len() == 4
            && (base.starts_with("COM") || base.starts_with("LPT"))
            && base.as_bytes()[3].is_ascii_digit())
}

// Walk every component, including missing-file reservations. Never follow a link.
fn ordinary(root: &Path, rel: &str) -> Result<PathBuf> {
    let mut path = root.to_path_buf();
    let mut parts = rel.split('/').peekable();
    while let Some(s) = parts.next() {
        if !valid_part(s) {
            return Err(format!(
                "Expected a checkout-relative path with forward slashes: {rel}"
            ));
        }
        path.push(s);
        match fs::symlink_metadata(&path) {
            Ok(m)
                if linked(&m)
                    || (parts.peek().is_some() && !m.is_dir())
                    || (parts.peek().is_none() && !m.is_file()) =>
            {
                return Err(format!("Linked or nonordinary path: {rel}"));
            }
            Ok(_) => (),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => (),
            Err(e) => return Err(problem(&path, e)),
        }
    }
    Ok(path)
}

fn read(root: &Path, name: &str) -> Result<String> {
    let path = ordinary(root, name)?;
    fs::read_to_string(&path).map_err(|e| problem(&path, e))
}

pub fn text_key(s: &str) -> String {
    digest(s.as_bytes())[..20].to_owned()
}

pub fn issue_id(s: &str) -> bool {
    s.strip_prefix("WS-")
        .is_some_and(|v| (3..=8).contains(&v.len()) && v.bytes().all(|b| b.is_ascii_digit()))
}

fn issues(text: &str) -> Result<BTreeMap<String, String>> {
    let mut rows = BTreeMap::new();
    let mut open = false;
    for line in text.lines() {
        if line.starts_with("## ") {
            open = line.trim() == "## Open";
        }
        if !open || !line.trim_start().starts_with('|') {
            continue;
        }
        let id = line.split('|').nth(1).unwrap_or("").trim();
        if !id.starts_with("WS-") {
            continue;
        }
        if !issue_id(id)
            || rows
                .insert(id.to_string(), line.trim().to_string())
                .is_some()
        {
            return Err(format!("Ambiguous or invalid issue row {id}"));
        }
    }
    if !text.lines().any(|l| l.trim() == "## Open") {
        return Err("Issue register has no Open section".into());
    }
    Ok(rows)
}

fn mains(text: &str) -> Result<Pair> {
    let mut role = None;
    let mut ids = BTreeMap::new();
    for line in text.lines() {
        if line.starts_with("## ") {
            role = match line.trim() {
                "## Claude Code sessions (current)" => Some(Side::Claude),
                "## Codex threads" => Some(Side::Codex),
                _ => None,
            };
        }
        let mut columns = line.split('|').skip(1).map(str::trim);
        if columns.next() != Some("WRECKSHOP · MAIN") {
            continue;
        }
        if let Some(side) = role {
            let id = columns.next().unwrap_or("").trim_matches('`');
            if id.len() < 8
                || !id
                    .bytes()
                    .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
                || ids.insert(side, id.to_string()).is_some()
            {
                return Err("Invalid or duplicate current MAIN identity".into());
            }
        }
    }
    let codex = ids
        .remove(&Side::Codex)
        .ok_or("Missing Codex MAIN in Sessions.md")?;
    let claude = ids
        .remove(&Side::Claude)
        .ok_or("Missing current Claude MAIN in Sessions.md")?;
    if claude == codex {
        return Err("Identical endpoints".into());
    }
    Ok(Pair { claude, codex })
}

pub struct Workspace {
    root: PathBuf,
    pub rows: BTreeMap<String, String>,
    canonical_issues: Option<issue_pages::Issues>,
    pub pair: Pair,
    pub queue: String,
    pub queue_id: String,
    // Held for the complete read/modify/commit. OS releases on exit, even on crash.
    _lock: File,
}

impl Workspace {
    pub fn open(root: &Path) -> Result<Self> {
        let root = root.canonicalize().map_err(|e| problem(root, e))?;
        if read(&root, ".git/HEAD")?.trim() != "ref: refs/heads/main" {
            return Err("Use the primary WRECKSHOP checkout on main".into());
        }
        let lock_path = ordinary(&root, &format!("{BOX}/desk.lock"))?;
        let dir = lock_path.parent().unwrap();
        if !dir.exists() {
            fs::create_dir(dir)
                .or_else(|e| {
                    if e.kind() == std::io::ErrorKind::AlreadyExists {
                        Ok(())
                    } else {
                        Err(e)
                    }
                })
                .map_err(|e| problem(dir, e))?;
        }
        let lock = OpenOptions::new()
            .read(true)
            .write(true)
            .create(true)
            .truncate(false)
            .open(&lock_path)
            .map_err(|e| problem(&lock_path, e))?;
        lock.lock().map_err(|e| problem(&lock_path, e))?;
        let pair = mains(&read(&root, ROSTER)?)?;
        let queue = read(&root, QUEUE)?;
        let queue_id = text_key(&queue);
        let index = read(&root, REGISTER)?;
        // Only the historical synthetic mail fixtures omit the issue directory.
        let legacy_fixture = std::env::var_os("WS_MAIN_TMP").is_some()
            && index.lines().any(|line| line.trim() == "| ID | Finding |")
            && [
                ".git/config",
                "markdowns/issues",
                "Cargo.toml",
                "tools/workflow/main/Cargo.toml",
            ]
            .iter()
            .all(|path| {
                fs::symlink_metadata(root.join(path))
                    .is_err_and(|error| error.kind() == std::io::ErrorKind::NotFound)
            });
        let (rows, canonical_issues) = if legacy_fixture {
            (issues(&index)?, None)
        } else {
            let canonical = issue_pages::checked(&root, &index)?;
            let rows = canonical.iter()
                .filter_map(|(id, issue)| issue.context(id).map(|row| (id.clone(), row)))
                .collect();
            (rows, Some(canonical))
        };
        Ok(Self {
            root,
            pair,
            rows,
            canonical_issues,
            queue,
            queue_id,
            _lock: lock,
        })
    }

    pub fn read_json<T: DeserializeOwned>(&self, file: &str) -> Result<Option<T>> {
        let path = ordinary(&self.root, &format!("{BOX}/{file}"))?;
        match fs::read(&path) {
            Ok(b) => serde_json::from_slice(&b)
                .map(Some)
                .map_err(|e| format!("Unreadable {file}: {e}")),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
            Err(e) => Err(problem(&path, e)),
        }
    }

    pub fn save<T: Serialize>(&self, name: &str, value: &T) -> Result<()> {
        let path = ordinary(&self.root, &format!("{BOX}/{name}"))?;
        let temp = path.with_extension(format!("{}-{}.tmp", std::process::id(), now()));
        let mut bytes = serde_json::to_vec_pretty(value).map_err(|e| e.to_string())?;
        bytes.push(b'\n');
        let mut out = File::create_new(&temp).map_err(|e| problem(&temp, e))?;
        out.write_all(&bytes)
            .and_then(|_| out.sync_all())
            .map_err(|e| problem(&temp, e))?;
        drop(out);
        fs::rename(&temp, &path).map_err(|e| problem(&path, e))
    }

    pub fn revision(&self, id: &str) -> Result<String> {
        let row = self
            .rows
            .get(id)
            .ok_or_else(|| format!("No open issue {id}"))?;
        Ok(text_key(&format!("{}\n{row}", self.queue_id)))
    }

    pub fn tracked(&self, id: &str) -> bool {
        self.canonical_issues
            .as_ref()
            .is_some_and(|issues| issues.contains_key(id))
    }

    pub fn has_issue_folders(&self) -> bool {
        self.canonical_issues.is_some()
    }

    pub fn issue_document(&self, id: &str) -> Option<Value> {
        self.canonical_issues.as_ref()?.get(id).map(|issue| issue.document())
    }

    pub fn check_live(&self, id: &str) -> Result<()> {
        let issue_changed = if id.is_empty() {
            false
        } else {
            let index = read(&self.root, REGISTER)?;
            match &self.canonical_issues {
                Some(issues) => issues.get(id) != Some(&issue_pages::check_entry(&self.root, &index, id)?),
                None => self.rows.get(id) != issues(&index)?.get(id),
            }
        };
        if self.queue != read(&self.root, QUEUE)?
            || self.pair != mains(&read(&self.root, ROSTER)?)?
            || issue_changed
        {
            return Err(
                "Queue, roster or issue changed. Read the current status and issue.".into(),
            );
        }
        Ok(())
    }

    pub fn source(&self, name: &str) -> Result<Option<String>> {
        if !name.is_ascii()
            || matches!(
                name.split('/')
                    .next()
                    .unwrap_or("")
                    .to_ascii_lowercase()
                    .as_str(),
                ".data" | ".git" | "old" | "enhancedgodotproject"
            )
        {
            return Err("Use primary project source paths only".into());
        }
        let path = ordinary(&self.root, name)?;
        let mut file = match File::open(&path) {
            Ok(f) => f,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(None),
            Err(e) => return Err(problem(&path, e)),
        };
        let mut hasher = Sha256::new();
        let mut buf = [0; 65536];
        loop {
            let n = file.read(&mut buf).map_err(|e| problem(&path, e))?;
            if n == 0 {
                break;
            }
            hasher.update(&buf[..n]);
        }
        Ok(Some(hex(&hasher.finalize())))
    }

    // A recent explicit stop wins. Old entries below the latest resumption are history.
    pub fn stopped(&self) -> bool {
        for line in self.queue.lines() {
            let heading = line
                .trim_start_matches(['#', ' ', '*', '\u{feff}'])
                .to_ascii_uppercase();
            if heading.starts_with("USER STOP") || heading.starts_with("STOP ALL WORK") {
                return true;
            }
            if heading.starts_with("RESUMED")
                || heading.starts_with("USER RESUME")
                || heading.starts_with("STAGE ONE RESUMED")
            {
                return false;
            }
        }
        false
    }

    pub fn receipt(
        &self,
        path: &str,
        fix: &crate::desk::Fix,
        before: &crate::desk::Files,
        taken: u64,
    ) -> Result<Value> {
        // runner.lua writes UTC to whole seconds. A copied old plan can have a fresh mtime.
        fn second(value: &Value) -> Result<u64> {
            let bad = "Missing or invalid verification UTC timestamp";
            let s = value.as_str().ok_or(bad)?;
            if s.len() != 20
                || !s.is_ascii()
                || &s[4..5] != "-"
                || &s[7..8] != "-"
                || &s[10..11] != "T"
                || &s[13..14] != ":"
                || &s[16..17] != ":"
                || &s[19..] != "Z"
            {
                return Err(bad.into());
            }
            let number = |v: &str| {
                if v.starts_with('+') {
                    Err(bad)
                } else {
                    v.parse::<u64>().map_err(|_| bad)
                }
            };
            let (y, m, d) = (number(&s[..4])?, number(&s[5..7])?, number(&s[8..10])?);
            let (h, min, sec) = (
                number(&s[11..13])?,
                number(&s[14..16])?,
                number(&s[17..19])?,
            );
            let leap = |y: u64| u64::from(y % 4 == 0 && (y % 100 != 0 || y % 400 == 0));
            let months = [31, 28 + leap(y), 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
            if y < 1970
                || !(1..=12).contains(&m)
                || !(1..=months[m as usize - 1]).contains(&d)
                || h > 23
                || min > 59
                || sec > 59
            {
                return Err(bad.into());
            }
            let days = (1970..y).map(|n| 365 + leap(n)).sum::<u64>()
                + months[..m as usize - 1].iter().sum::<u64>()
                + d
                - 1;
            Ok(days * 86400 + h * 3600 + min * 60 + sec)
        }
        if !path.starts_with(".data/validation/verification/") || !path.ends_with("/result.json") {
            return Err("Expected the original verification result.json".into());
        }
        let text = read(&self.root, path)?;
        let r: Value = serde_json::from_str(&text).map_err(|e| e.to_string())?;
        let run = r["run"].as_str().ok_or("No run ID")?;
        let dir = format!(".data/validation/verification/{run}");
        if run.is_empty()
            || !run.bytes().all(|b| b.is_ascii_alphanumeric() || b == b'-')
            || path != format!("{dir}/result.json")
            || r["schema"] != 1
            || r["diagnostic"] != false
            || r["offline"] != true
            || r["host"] != "windows"
            || r["host_arch"] != "x86_64"
            || r["target"] != "windows"
            || r["target_arch"] != "x86_64"
            || r["result"] != "pass"
            || !matches!(
                r["route"].as_str(),
                Some("test-case" | "test-suite" | "test-batch")
            )
        {
            return Err("Expected an ordinary passing Windows x64 offline verification run".into());
        }
        if !crate::grant::selectors(&fix.selector) {
            return Err("Expected suite/case selectors".into());
        }
        if fix.selector.contains('+') && r["route"] != "test-batch" {
            return Err("Multiple selectors require an ordinary test-batch receipt".into());
        }
        let selections = r["selections"].as_array().ok_or("Missing selections")?;
        let mut named = Vec::new();
        for selector in fix.selector.split('+') {
            let (suite, case) = selector.split_once('/').ok_or("Expected suite/case")?;
            let mut matches = selections.iter().enumerate().filter(|(_, v)| {
                v["suite"] == suite
                    && v["requested"]
                        .as_array()
                        .is_some_and(|xs| xs.iter().any(|x| x == case))
            });
            let (index, selection) = matches
                .next()
                .ok_or("Receipt did not complete the requested case")?;
            if matches.next().is_some() || selection["selection"] != index + 1 {
                return Err("Ambiguous selection identity".into());
            }
            named.push((selector, index));
        }
        let mut previous = second(&r["startedUtc"])?;
        if previous < taken / 1000 {
            return Err("Recorded run predates Codex pickup".into());
        }
        for (i, row) in selections.iter().enumerate() {
            let requested = row["requested"]
                .as_array()
                .ok_or("Missing requested cases")?;
            let mut unique = std::collections::BTreeSet::new();
            let suite = row["suite"].as_str().ok_or("Missing verification suite")?;
            let start = second(&row["startedUtc"])?;
            let end = second(&row["finishedUtc"])?;
            if row["run"] != run
                || row["selection"] != i + 1
                || row["work"] != format!("{}-{suite}", i + 1)
                || row["result"] != "pass"
                || row["diagnostic"] == true
                || start < previous
                || end < start
                || !matches!(row["scope"].as_str(), Some("case" | "suite"))
                || (row["scope"] == "case" && requested.len() != 1)
                || requested.is_empty()
                || requested.iter().any(|id| {
                    !id.as_str()
                        .is_some_and(|s| !s.is_empty() && unique.insert(s))
                })
                || row["completed"] != row["requested"]
                || row["observed"] != row["requested"]
            {
                return Err(format!(
                    "Selection {} did not complete its exact requested cases in order",
                    i + 1
                ));
            }
            previous = end;
        }
        let finished = second(&r["finishedUtc"])?;
        if finished < previous || finished > now() / 1000 {
            return Err("Invalid verification terminal time".into());
        }
        // Several requested cases may share one suite selection and one original leaf.
        let mut leaves = BTreeMap::new();
        for &(_, index) in &named {
            if let std::collections::btree_map::Entry::Vacant(slot) = leaves.entry(index) {
                let leaf = read(&self.root, &format!("{dir}/selection-{}.json", index + 1))?;
                if serde_json::from_str::<Value>(&leaf).map_err(|e| e.to_string())?
                    != selections[index]
                {
                    return Err("Selection and original result disagree".into());
                }
                slot.insert(digest(leaf.as_bytes()));
            }
        }
        let plan_path = ordinary(&self.root, &format!("{dir}/plan.json"))?;
        let when = fs::metadata(&plan_path)
            .and_then(|m| m.modified())
            .map_err(|e| problem(&plan_path, e))?;
        if when
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_millis()
            < taken as u128
        {
            return Err("Plan predates Codex pickup".into());
        }
        let plan = fs::read(&plan_path).map_err(|e| problem(&plan_path, e))?;
        let p: Value = serde_json::from_slice(&plan).map_err(|e| e.to_string())?;
        // Reconstruct the immutable plan by undoing only runner.lua's successful transitions.
        let mut initial = r.clone();
        initial["result"] = json!("incomplete");
        initial.as_object_mut().unwrap().remove("finishedUtc");
        for row in initial["selections"].as_array_mut().unwrap() {
            row["result"] = json!("unstarted");
            row["observed"] = json!([]);
            row["completed"] = json!([]);
            for key in ["startedUtc", "finishedUtc", "work"] {
                row.as_object_mut().unwrap().remove(key);
            }
        }
        if p != initial {
            return Err("Original plan and result disagree".into());
        }
        // A passing sibling outside the request cannot supply a missing input.
        let mut inputs = BTreeMap::new();
        for &index in leaves.keys() {
            let sources = selections[index]["sources"]
                .as_array()
                .ok_or("Missing selected source bindings")?;
            let mut paths = std::collections::BTreeSet::new();
            for entry in sources {
                let file = entry["path"].as_str().ok_or("Missing source binding path")?;
                let sha = entry["sha256"].as_str().ok_or("Missing source binding digest")?;
                if !paths.insert(file) || inputs.insert(file, sha).is_some_and(|old| old != sha) {
                    return Err(format!("Unexpected source binding: {file}"));
                }
            }
        }
        if !before.keys().eq(fix.files.keys()) {
            return Err("Checkout and fix path lists differ".into());
        }
        let mut unbound = Vec::new();
        for (file, hash) in &fix.files {
            if hash.is_none() {
                return Err(format!(
                    "Pending independent proof for deleted or missing source: {file}"
                ));
            }
            if let Some(&bound) = inputs.get(file.as_str()) {
                if hash.as_deref() != Some(bound) {
                    return Err(format!("Unexpected source binding: {file}"));
                }
            } else if &before[file] != hash {
                return Err(format!(
                    "Pending independent proof for changed source outside this selection: {file}"
                ));
            } else {
                unbound.push(file);
            }
        }
        if unbound.len() == fix.files.len() {
            return Err(
                "Pending independent proof: no checkout input bound by this selection".into(),
            );
        }
        let mut receipt = json!({
            "run":run,"path":path,"sha256":digest(text.as_bytes()),"plan_sha256":digest(&plan),
            "requires_independent_review":true,"unbound_files":unbound
        });
        if let [(_, index)] = named.as_slice() {
            receipt["selection"] = json!(*index + 1);
            receipt["selection_sha256"] = json!(leaves[index]);
        } else {
            receipt["proofs"] = Value::Array(
                named
                    .into_iter()
                    .map(|(selector, index)| {
                        json!({
                            "selector":selector,"selection":index + 1,
                            "selection_sha256":leaves[&index]
                        })
                    })
                    .collect(),
            );
        }
        Ok(receipt)
    }
}
