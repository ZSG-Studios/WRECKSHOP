use super::*;
use regex::Regex;
use std::sync::LazyLock;
use std::{collections::{BTreeMap, HashSet}, time::SystemTime};

#[derive(Debug, PartialEq)]
struct Stamp(bool, u64, SystemTime, Option<SystemTime>);
type Scan = BTreeMap<PathBuf, Stamp>;

#[derive(Default)]
pub struct Survey {
    seen: BTreeMap<String, Scan>,
    pub count: usize,
}

fn stamp(item: &fs::Metadata) -> Result<Stamp> {
    Ok(Stamp(item.is_dir(), item.len(), item.modified()?, item.created().ok()))
}

// Keep scanning after finding regular files. Any additional link holds admission.
fn walk(root: &Path, dir: &Path, nodes: &mut Scan) -> Result<bool> {
    let mut retained = false;
    for entry in fs::read_dir(dir)? {
        let path = entry?.path();
        let item = plain(&path)?;
        if root == dir && item.is_dir() && path.ends_with("xmake") { continue; }
        nodes.insert(path.clone(), stamp(&item)?);
        if item.is_file() { retained = true; }
        else { retained |= walk(root, &path, nodes)?; }
    }
    Ok(retained)
}

pub fn retained(root: &Path) -> Result<bool> {
    ordinary(root, false)?;
    walk(root, root, &mut Scan::new())
}

pub fn survey(root: &Path, ledger: &Path, tickets: &[Value], prior: Option<&Survey>) -> Result<Survey> {
    let mut out = Survey { count: 1, ..Default::default() };
    let mut reserved = HashSet::new();
    for ticket in tickets {
        if reserved.insert(format!(".data/tmp/validation-{}/build", field(ticket, "slot")?)) { out.count += 1; }
    }
    let mut locations = HashSet::from([".data/tmp/bf0/.data/build".to_owned(), ".data/tmp/llvm/.data/build".to_owned()]);
    for entry in fs::read_dir(root.join(".data/tmp"))? {
        let name = entry?.file_name().into_string().map_err(|_| "invalid output name")?;
        if name.to_ascii_lowercase().starts_with("validation-") && !name.eq_ignore_ascii_case("validation-lifecycle") {
            locations.insert(format!(".data/tmp/{name}/build"));
        }
    }
    let extra = ledger.join("engine-output-roots.json");
    if exists(&extra)? {
        for name in load(&extra)?["roots"].as_array().ok_or("invalid engine root list")? {
            locations.insert(name.as_str().ok_or("invalid root")?.to_owned());
        }
    }
    let pattern = Regex::new(r"^\.data/tmp/[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}/(?:\.data/)?build$")?;
    for relative in locations {
        require(pattern.is_match(&relative) && !relative.to_ascii_lowercase().starts_with(".data/tmp/validation-lifecycle/"),
            "unresolved declared engine location")?;
        if reserved.contains(&relative) { continue; }
        let mut path = root.to_path_buf();
        let mut present = true;
        for component in relative.split('/') {
            path.push(component);
            if !exists(&path)? { present = false; break; }
            require(plain(&path)?.is_dir(), "unexpected engine build root")?;
        }
        if !present { continue; }
        if let Some(previous) = prior {
            let snapshot = previous.seen.get(&relative).ok_or("new or released engine build root")?;
            // Recheck paths in parent-first order without a second directory walk under the ledger lock.
            for (file, expected) in snapshot {
                require(stamp(&plain(file)?)? == *expected, "changed engine build item")?;
            }
            out.seen.insert(relative, Scan::new());
        } else {
            let mut nodes = Scan::new();
            nodes.insert(path.clone(), stamp(&plain(&path)?)?);
            if walk(&path, &path, &mut nodes)? { out.count += 1; }
            out.seen.insert(relative, nodes);
        }
    }
    if let Some(previous) = prior {
        require(previous.seen.keys().all(|name| out.seen.contains_key(name) || reserved.contains(name)),
            "engine build root disappeared")?;
    }
    Ok(out)
}

fn safe_segments(path: &str) -> bool {
    path.split('/').all(|part| {
        let name = part.split('.').next().unwrap_or_default().to_ascii_lowercase();
        !part.is_empty() && !part.ends_with(['.', ' ']) && !matches!(name.as_str(), "con"|"prn"|"aux"|"nul")
            && !(name.len() == 4 && (name.starts_with("com") || name.starts_with("lpt"))
                && name.as_bytes()[3].is_ascii_digit())
    })
}

const NUGET_MANIFEST: &str = "[Content_Types].xml";

pub fn valid_name(root: &Path, name: &str, xmake: &str) -> Result<bool> {
    if !safe_segments(name) { return Ok(false); }
    static ORDINARY: LazyLock<Regex> = LazyLock::new(|| Regex::new(r"^(build|tools|cache)/[a-zA-Z0-9_.+@/-]+$").unwrap());
    if ORDINARY.is_match(name) { return Ok(true); }
    if let Some(directory) = name.strip_suffix(NUGET_MANIFEST).and_then(|prefix| prefix.strip_suffix('/')).filter(|dir|
        dir.starts_with("tools/mono/") && ORDINARY.is_match(dir)) {
        let packages = load(&root.join("tools/pipeline/backends/windows/packages.json"))?;
        for package in ["monowasi", "monosdk", "monotargets"] {
            if directory.strip_prefix("tools/") == Some(field(&packages[package], "Directory")?) {
                return Ok(true);
            }
        }
        return Ok(false);
    }
    let templates = Regex::new(r"^tools/(xmake/[0-9]+\.[0-9]+\.[0-9]+)/xmake/scripts/vsxmake/vsproj/templates/(csproj|sln|vcxproj(?:\.filters)?)/(.+)$").unwrap();
    let Some(caps) = templates.captures(name) else { return Ok(false); };
    Ok(&caps[1] == xmake && ((&caps[2] != "sln" && &caps[3] == format!("#target#.{}", &caps[2])) ||
        Regex::new(r"^[A-Za-z][A-Za-z0-9.]*\([a-z_]+(?:,[a-z_]+)*\)$").unwrap().is_match(&caps[3])))
}

pub struct Scope {
    pub preview: bool,
    pub review_plan: bool,
    pub private_helper: Option<Value>,
    exact_paths: bool,
    roots: Vec<String>,
    keep: Vec<String>
}

fn beneath(path: &str, root: &str) -> bool {
    path == root || path.strip_prefix(root).is_some_and(|tail| tail.starts_with('/'))
}

impl Scope {
    pub fn read(ledger: &Path, ticket: &Value) -> Result<Self> {
        let file = ledger.join(format!("{}.scope.json", field(ticket, "slot")?));
        ordinary(&file, true)?;
        let bytes = fs::read(file)?;
        require(digest(&bytes) == field(ticket, "scopeSha")?, "unapproved cleanup scope")?;
        // A plain Value would silently keep the last duplicate policy key.
        #[derive(serde::Deserialize)]
        struct Policy {
            mode: String,
            #[serde(default,rename="requirePlanApproval")]
            review: Value,
        }
        let policy: Policy = serde_json::from_slice(&bytes)?;
        let scope: Value = serde_json::from_slice(&bytes)?;
        for key in ["slot", "job", "phase"] { require(field(&scope,key)? == field(ticket,key)?, "wrong scope owner or phase")?; }
        let mode = policy.mode.as_str();
        require(matches!(mode, "apply"|"preview"), "wrong cleanup mode")?;
        let review_plan = match scope.get("requirePlanApproval").map(|_|&policy.review) {
            None => false,
            Some(Value::Bool(true)) if mode == "apply" => true,
            _ => return Err("invalid independent plan approval policy".into()),
        };
        let exact_paths = cfg!(target_os="linux") && scope.get("slotTools").is_some();
        let safe = Regex::new(r"^(build|tools|cache)(/[a-zA-Z0-9_.+-]+)*$")?;
        let paths = |key: &str| -> Result<Vec<String>> {
            let mut out = Vec::new();
            for path in scope[key].as_array().ok_or("malformed cleanup roots")? {
                let name = path.as_str().ok_or("invalid scope path")?;
                require(safe.is_match(name) && safe_segments(name), "unowned cleanup scope")?;
                out.push(if exact_paths {name.to_owned()} else {name.to_ascii_lowercase()});
            }
            Ok(out)
        };
        let roots = paths("roots")?;
        require(!roots.is_empty(), "missing owned roots")?;
        Ok(Self { preview: mode == "preview", review_plan, exact_paths, private_helper: scope.get("privateHelper").cloned(),
            roots, keep: paths("retain")? })
    }

    pub(crate) fn key(&self, path: &str) -> String {
        if self.exact_paths {path.to_owned()} else {path.to_ascii_lowercase()}
    }

    pub fn owned(&self, path: &str) -> bool {
        let name = self.key(path);
        !self.keep.iter().any(|k| beneath(&name,k)) && !self.roots.contains(&name)
            && self.roots.iter().any(|r| beneath(&name,r))
    }

    pub fn owned_tree(&self, path: &str) -> bool {
        let name = self.key(path);
        self.owned(&name) && !self.keep.iter().chain(&self.roots).any(|p| beneath(p,&name))
    }

    #[cfg(unix)]
    pub(crate) fn covers_directory(&self, name: &str) -> bool {
        self.roots.iter().any(|r| beneath(name,r)) &&
            !self.roots.iter().any(|r| r != name && beneath(r,name)) &&
            !self.keep.iter().any(|r| beneath(name,r) || beneath(r,name))
    }

    fn visit(&self, base: &Path, name: &str, rows: &mut Vec<Value>) -> Result<()> {
        let relative = self.key(name);
        let file = base.join(name);
        let kind = if self.keep.iter().any(|k| beneath(&relative,k)) { "retained-boundary" }
        else if !self.roots.iter().any(|r| beneath(&relative,r) || beneath(r,&relative)) { "unowned-boundary" }
        else if let Ok(item) = plain(&file) {
            if item.is_dir() {
                for child in fs::read_dir(&file)? {
                    let leaf = child?.file_name().into_string().map_err(|_| "unrepresentable file")?;
                    self.visit(base, &format!("{name}/{leaf}"), rows)?;
                }
                return Ok(());
            }
            if self.owned(name) {
                rows.push(json!({"relative":name, "kind":"owned-file", "bytes":item.len()}));
                return Ok(());
            }
            "unexpected-boundary"
        } else { "linked-boundary" };
        rows.push(json!({"relative":name,"kind":kind,"bytes":null}));
        Ok(())
    }

    pub fn rows(&self, base: &Path) -> Result<Vec<Value>> {
        ordinary(base, false)?;
        let mut rows = Vec::new();
        for name in ["build","tools","cache"] {
            if exists(&base.join(name))? { self.visit(base, name, &mut rows)?; }
        }
        Ok(rows)
    }
}
