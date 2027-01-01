use crate::{Result, workspace};
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, BTreeSet},
    fs::{self, File, Metadata},
    io::{self, Write},
    path::{Path, PathBuf},
};

pub(crate) mod date;
mod zip;

const NAMES: [&str; 4] = ["README.md", "repair.md", "review.md", "verification.md"];
type Members = BTreeMap<String, Vec<u8>>;

struct Snapshot {
    bytes: Vec<u8>,
    members: Members,
    ids: BTreeSet<String>,
}

fn io_error(path: &Path, error: io::Error) -> String {
    format!("{}: {error}", path.display())
}

fn linked(metadata: &Metadata) -> bool {
    if metadata.file_type().is_symlink() {
        return true;
    }
    #[cfg(windows)]
    {
        use std::os::windows::fs::MetadataExt;
        metadata.file_attributes() & 0x400 != 0
    }
    #[cfg(not(windows))]
    {
        false
    }
}

fn ordinary(path: &Path, directory: bool) -> Result<bool> {
    match fs::symlink_metadata(path) {
        Ok(meta) if !linked(&meta) && (if directory { meta.is_dir() } else { meta.is_file() }) => {
            Ok(true)
        }
        Ok(_) => Err(format!("Linked or nonordinary archive path: {}", path.display())),
        Err(err) if err.kind() == io::ErrorKind::NotFound => Ok(false),
        Err(err) => Err(io_error(path, err)),
    }
}

fn directory(root: &Path) -> Result<PathBuf> {
    if !ordinary(root, true)? {
        return Err(format!("Missing archive checkout: {}", root.display()));
    }
    let mut folder = root.to_path_buf();
    for component in ["markdowns", "issues", "archive"] {
        folder.push(component);
        if !ordinary(&folder, true)? && component != "archive" {
            return Err(format!("Missing archive parent: {}", folder.display()));
        }
    }
    Ok(folder)
}

fn valid_id(id: &str) -> bool {
    id.strip_prefix("WS-")
        .is_some_and(|number| number.len() == 3 && number.bytes().all(|byte| byte.is_ascii_digit()))
}

fn overview_metadata(text: &str) -> impl Iterator<Item = &str> {
    text.lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .take_while(|line| !line.starts_with("## "))
}

fn member_ids(day: &str, members: &Members) -> Result<BTreeSet<String>> {
    let mut ids = BTreeSet::new();
    for (name, bytes) in members {
        let (id, leaf) = name
            .split_once('/')
            .filter(|(id, leaf)| valid_id(id) && NAMES.contains(leaf))
            .ok_or_else(|| format!("{day}: unexpected archive member {name}"))?;
        let content = std::str::from_utf8(bytes)
            .map_err(|err| format!("{day}: {name} is not UTF-8: {err}"))?;
        if leaf == "README.md" {
            let heading = format!("# {id} — ");
            let archive = format!("**Archive UTC** {day}");
            let mut metadata = overview_metadata(content);
            let valid_heading = metadata.next().is_some_and(|line| line.starts_with(&heading));
            let metadata: Vec<_> = metadata.collect();
            if !valid_heading
                || !metadata.contains(&"**State** Closed")
                || !metadata.contains(&archive.as_str())
            {
                return Err(format!("{day}: {id} does not identify a closed snapshot of this day"));
            }
        }
        ids.insert(id.to_owned());
    }
    if ids.is_empty() {
        return Err(format!("{day}: empty daily archive"));
    }
    for id in &ids {
        for leaf in NAMES {
            if !members.contains_key(&format!("{id}/{leaf}")) {
                return Err(format!("{day}: missing archive member {id}/{leaf}"));
            }
        }
    }
    Ok(ids)
}

fn read_snapshot(path: &Path, day: &str) -> Result<Option<Snapshot>> {
    if !ordinary(path, false)? {
        return Ok(None);
    }
    let bytes = fs::read(path).map_err(|err| io_error(path, err))?;
    let members = zip::decode(&bytes).map_err(|err| format!("{day}: {err}"))?;
    let ids = member_ids(day, &members)?;
    Ok(Some(Snapshot { bytes, members, ids }))
}

pub(crate) fn watch_matches(root: &Path, id: &str, overview: &str, details: &[String; 3]) -> Result<bool> {
    if !valid_id(id) {
        return Err(format!("Invalid issue ID {id}"));
    }
    let mut lines = overview_metadata(overview);
    let heading = format!("# {id} — ");
    if !lines.next().is_some_and(|line| line.starts_with(&heading)) {
        return Err(format!("{id}: missing matching issue heading"));
    }
    if lines.next() != Some("[Issue register](../../issues.md)") {
        return Err(format!("{id}: missing issue register link"));
    }
    let mut field = |prefix: &str| {
        lines
            .next()
            .and_then(|line| line.strip_prefix(prefix))
            .filter(|value| !value.is_empty())
            .ok_or_else(|| format!("{id}: missing {}", prefix.trim()))
    };
    field("**Stage** ")?;
    let state = field("**State** ")?;
    field("**Owner** ")?;
    if state != "Closed" {
        return Ok(false);
    }
    let closed = field("**Closed UTC** ")?;
    let day = field("**Archive UTC** ")?;
    date::validate(day)?;
    if closed != "Unknown" {
        date::validate(closed)?;
        if closed != day {
            return Err("Archive UTC must equal the verified Closed UTC".into());
        }
    }
    if day > date::today()?.as_str() {
        return Err(format!("{id}: future Archive UTC {day}"));
    }

    let path = directory(root)?.join(format!("{day}.zip"));
    let Some(snapshot) = read_snapshot(&path, day)? else {
        return Ok(false);
    };
    let pages = std::iter::once(overview).chain(details.iter().map(String::as_str));
    Ok(NAMES.into_iter().zip(pages).all(|(leaf, body)| {
        snapshot.members.get(&format!("{id}/{leaf}")).map(Vec::as_slice) == Some(body.as_bytes())
    }))
}

fn read_archives(folder: &Path, today: &str) -> Result<BTreeMap<String, Snapshot>> {
    let mut archives = BTreeMap::new();
    if !ordinary(folder, true)? {
        return Ok(archives);
    }
    for entry in fs::read_dir(folder).map_err(|err| io_error(folder, err))? {
        let entry = entry.map_err(|err| io_error(folder, err))?;
        let file = entry.file_name();
        let day = file
            .to_str()
            .and_then(|name| name.strip_suffix(".zip"))
            .ok_or_else(|| format!("Unexpected file in daily archive directory: {file:?}"))?;
        date::validate(day)?;
        if day > today {
            return Err(format!("{day}: future UTC archive day"));
        }
        let snapshot = read_snapshot(&entry.path(), day)?
            .ok_or_else(|| format!("{day}: archive disappeared during read"))?;
        archives.insert(day.to_owned(), snapshot);
    }
    Ok(archives)
}

pub(crate) fn index_section(root: &Path) -> Result<String> {
    let today = date::today()?;
    let archives = read_archives(&directory(root)?, &today)?;
    if archives.is_empty() {
        return Ok(String::new());
    }
    let mut section = String::from("## Daily archives\n\n");
    for day in archives.keys() {
        let label = if day == &today {
            format!("{day} UTC (provisional through {day} UTC)")
        } else {
            format!("{day} UTC")
        };
        section.push_str(&format!("- [{label}](issues/archive/{day}.zip)\n"));
    }
    Ok(section)
}

fn publish(folder: &Path, day: &str, today: &str, bytes: &[u8], previous: Option<&Snapshot>) -> Result<()> {
    let parent = folder.parent().ok_or("Missing issue archive parent")?;
    let staging = parent.join(format!(".archive-{day}-{}.tmp", std::process::id()));
    let target = folder.join(format!("{day}.zip"));
    let mut file = File::create_new(&staging).map_err(|err| io_error(&staging, err))?;
    let prepared = file.write_all(bytes).and_then(|()| file.sync_all());
    drop(file);
    let publication = (|| {
        prepared.map_err(|err| io_error(&staging, err))?;
        let staged = fs::read(&staging).map_err(|err| io_error(&staging, err))?;
        if staged != bytes {
            return Err(format!("{day}: staged archive bytes changed"));
        }
        let observed = read_snapshot(&target, day)?;
        if observed.as_ref().map(|archive| &archive.bytes) != previous.map(|archive| &archive.bytes) {
            return Err(format!("{day}: archive changed before publication"));
        }
        if date::today()? != today {
            return Err(format!("{day}: UTC day changed before publication"));
        }
        if previous.is_some() {
            fs::rename(&staging, &target).map_err(|err| io_error(&target, err))?;
        } else {
            // Publish an absent destination without overwriting any concurrent arrival.
            fs::hard_link(&staging, &target).map_err(|err| io_error(&target, err))?;
        }
        Ok(())
    })();
    let cleanup = if publication.is_ok() && previous.is_some() {
        Ok(())
    } else {
        fs::remove_file(&staging).map_err(|err| io_error(&staging, err))
    };
    match (publication, cleanup) {
        (Ok(()), Ok(())) => Ok(()),
        (Err(primary), Err(cleanup)) => Err(format!("{primary}; temporary cleanup failed: {cleanup}")),
        (Err(error), Ok(())) | (Ok(()), Err(error)) => Err(error),
    }
}

pub(crate) fn run(root: &Path, write: bool) -> Result<Value> {
    let today = date::today()?;
    let folder = directory(root)?;
    let inputs = workspace::archive_inputs(root)?;
    let archives = read_archives(&folder, &today)?;
    let mut expected = BTreeMap::<String, Members>::new();

    for (id, (pages, current, earlier)) in &inputs {
        if let Some(day) = current {
            date::validate(day)?;
            if day > &today {
                return Err(format!("{id}: future Archive UTC {day}"));
            }
            let unknown = overview_metadata(&pages[0]).any(|line| line == "**Closed UTC** Unknown");
            if unknown && day != &today
                && !archives.get(day).is_some_and(|snapshot| snapshot.ids.contains(id))
            {
                return Err(format!(
                    "{id}: first archive admission for Unknown Closed UTC must use {today}, not {day}"
                ));
            }
            let entries = expected.entry(day.clone()).or_default();
            for (leaf, page) in NAMES.into_iter().zip(pages) {
                entries.insert(format!("{id}/{leaf}"), page.as_bytes().to_vec());
            }
        }
        for day in earlier {
            date::validate(day)?;
            if !archives.get(day).is_some_and(|snapshot| snapshot.ids.contains(id)) {
                return Err(format!("{id}: missing Earlier archives snapshot on {day}"));
            }
        }
    }
    for (day, snapshot) in &archives {
        for id in &snapshot.ids {
            let (_, current, earlier) = inputs.get(id)
                .ok_or_else(|| format!("{day}: archived issue {id} has no canonical folder"))?;
            if current.as_ref() != Some(day) && !earlier.contains(day) {
                return Err(format!("{day}: {id} has no matching Archive UTC or Earlier archives"));
            }
        }
    }

    let mut changes = BTreeMap::new();
    for (day, entries) in expected {
        member_ids(&day, &entries)?;
        let previous = archives.get(&day);
        let mut combined = previous.map(|snapshot| snapshot.members.clone()).unwrap_or_default();
        let mut missing = BTreeSet::new();
        for (name, bytes) in entries {
            match combined.get(&name) {
                Some(original) if original != &bytes => {
                    return Err(format!("{day}: current text differs from archived member {name}"));
                }
                Some(_) => {}
                None => {
                    missing.insert(name.split_once('/').expect("validated member").0.to_owned());
                    combined.insert(name, bytes);
                }
            }
        }
        if !missing.is_empty() {
            let ids = missing.into_iter().collect::<Vec<_>>().join(", ");
            if !write || (previous.is_some() && day != today) {
                return Err(format!("{day}: missing closed snapshots for {ids}"));
            }
            let bytes = zip::encode(&day, &combined)?;
            if zip::decode(&bytes)? != combined {
                return Err(format!("{day}: generated archive does not preserve all member bytes"));
            }
            changes.insert(day, (bytes, combined));
        }
    }

    let mut written = Vec::new();
    for (day, (bytes, members)) in changes {
        if date::today()? != today {
            return Err(format!("{day}: UTC day changed before publication"));
        }
        if workspace::archive_inputs(root)? != inputs {
            return Err(format!("{day}: canonical issue inputs changed before publication"));
        }
        if !ordinary(&folder, true)? {
            fs::create_dir(&folder).map_err(|err| io_error(&folder, err))?;
        }
        directory(root)?;
        publish(&folder, &day, &today, &bytes, archives.get(&day))?;
        let target = folder.join(format!("{day}.zip"));
        let snapshot = read_snapshot(&target, &day)?
            .ok_or_else(|| format!("{day}: archive missing after publication"))?;
        if snapshot.bytes != bytes || snapshot.members != members {
            return Err(format!("{day}: archive differs after publication"));
        }
        written.push(day);
    }

    let verified = read_archives(&folder, &today)?;
    let days: Vec<_> = verified.iter().map(|(day, snapshot)| json!({
        "day": day,
        "provisional": day == &today,
        "issues": snapshot.ids
    })).collect();
    Ok(json!({"result": "pass", "utc_day": today, "archives": days, "written": written}))
}
