use super::{REGISTER, digest, linked, read};
use crate::{Result, archive};
use serde_json::{Value, json};
use std::{collections::{BTreeMap, BTreeSet}, fmt::Write, fs, path::Path};

const OPEN_STATES: [&str; 7] = [
    "Needs repair",
    "Repairing",
    "Review",
    "Integrated pending offline verification",
    "Pending live verification",
    "Verifying",
    "Awaiting prerequisite",
];
const PAGE_SECTIONS: [&str; 4] = ["Finding", "Repair and review", "Verification", "History"];

fn stage(value: &str) -> Option<u32> {
    let number = value.strip_prefix("Stage ")?;
    if number.starts_with('0') || !number.bytes().all(|b| b.is_ascii_digit()) {
        return None;
    }
    number.parse().ok()
}

fn folder_id(id: &str) -> bool {
    id.strip_prefix("WS-")
        .is_some_and(|n| n.len() == 3 && n.bytes().all(|b| b.is_ascii_digit()))
}

fn issue_link(text: &str, id: &str) -> Result<String> {
    let suffix = format!("](issues/{id}/README.md)");
    text.strip_prefix('[')
        .and_then(|text| text.strip_suffix(suffix.as_str()))
        .filter(|label| !label.trim().is_empty() && !label.contains(['[', ']']))
        .map(str::to_owned)
        .ok_or_else(|| format!("{id}: expected the matching relative issue link"))
}

fn fields(line: &str) -> Option<Vec<&str>> {
    Some(line.trim().strip_prefix('|')?.strip_suffix('|')?.split('|').map(str::trim).collect())
}

fn table_rule(cells: &[&str]) -> bool {
    cells.iter().all(|cell| {
        let body = cell.trim_matches(':');
        body.len() >= 3 && body.bytes().all(|byte| byte == b'-')
    })
}

#[derive(PartialEq, Eq)]
struct OpenIssue {
    title: String,
    owner: String,
    state: String,
    next: String,
}

struct Register {
    issues: BTreeMap<String, Option<OpenIssue>>,
    stages: BTreeMap<u32, usize>,
    states: BTreeMap<String, usize>,
}

fn open_row<'a>(cells: &[&'a str]) -> Result<(&'a str, OpenIssue)> {
    let [id, link, owner, state, next] = cells else {
        return Err("Open: expected ID, title, owner, state and next check".into());
    };
    if !folder_id(id) || owner.is_empty() || next.is_empty() || !OPEN_STATES.contains(state) {
        return Err(format!("Open: malformed row {id}"));
    }
    Ok((*id, OpenIssue {
        title: issue_link(link, id)?,
        owner: (*owner).to_owned(),
        state: (*state).to_owned(),
        next: (*next).to_owned(),
    }))
}

fn closed_links(mut line: &str) -> Result<Vec<&str>> {
    let mut ids = Vec::new();
    line = line.trim().trim_start_matches("- ");
    while !line.is_empty() {
        let Some((label, rest)) = line.strip_prefix('[').and_then(|s| s.split_once("](")) else {
            return Err("Closed: expected only linked issue IDs".into());
        };
        if !folder_id(label) {
            return Err(format!("Closed: invalid issue ID {label}"));
        }
        let path = format!("issues/{label}/README.md)");
        line = rest.strip_prefix(path.as_str())
            .ok_or_else(|| format!("Closed: wrong link for {label}"))?
            .trim_start_matches(|c: char| c.is_whitespace() || matches!(c, ',' | '·' | '|'));
        ids.push(label);
    }
    if ids.is_empty() {
        return Err("Closed: expected an issue link after the bullet".into());
    }
    Ok(ids)
}

fn register(text: &str) -> Result<Register> {
    let mut out = Register { issues: BTreeMap::new(), stages: BTreeMap::new(), states: BTreeMap::new() };
    let mut section = "";
    let mut open_seen = false;
    let mut closed_seen = false;
    let mut open_header = false;
    let mut total_open = None;
    for line in text.lines().map(str::trim).filter(|line| !line.is_empty()) {
        if let Some(heading) = line.strip_prefix("## ") {
            section = heading;
            let seen = match section {
                "Open" => &mut open_seen,
                "Closed" => &mut closed_seen,
                _ => continue,
            };
            if std::mem::replace(seen, true) {
                return Err(format!("Duplicate register section {section}"));
            }
            continue;
        }
        if section == "Closed" {
            for id in closed_links(line)? {
                if out.issues.insert(id.to_owned(), None).is_some() {
                    return Err(format!("Duplicate issue ID {id}"));
                }
            }
            continue;
        }
        let Some(cells) = fields(line) else {
            if section == "Open" {
                return Err("Open: expected table rows".into());
            }
            continue;
        };
        if table_rule(&cells) {
            continue;
        }
        if section == "Open" {
            if cells.first() == Some(&"ID") {
                if cells.len() != 5 || cells[2] != "Owner" || cells[3] != "State" {
                    return Err("Open: expected ID, title, Owner, State and next check columns".into());
                }
                if std::mem::replace(&mut open_header, true) {
                    return Err("Open: duplicate header".into());
                }
                continue;
            }
            let (id, issue) = open_row(&cells)?;
            if out.issues.insert(id.to_owned(), Some(issue)).is_some() {
                return Err(format!("Duplicate issue ID {id}"));
            }
        } else if matches!(cells.first().copied(), Some("**Total open**" | "Total open")) {
            let ["**Total open**", count] = cells.as_slice() else {
                return Err("Expected a two-column **Total open** row".into());
            };
            let count = count.strip_prefix("**")
                .and_then(|value| value.strip_suffix("**"))
                .unwrap_or(count);
            if count.is_empty() || !count.bytes().all(|byte| byte.is_ascii_digit()) {
                return Err("Invalid Total open count".into());
            }
            let count = count.parse::<usize>().map_err(|_| "Invalid Total open count")?;
            if total_open.replace(count).is_some() {
                return Err("Duplicate Total open row".into());
            }
        } else if let [label, count] = cells.as_slice() {
            let parse_count = || count.parse::<usize>()
                .map_err(|_| format!("Invalid open count for {label}"));
            let duplicate = if let Some(stage) = stage(label) {
                out.stages.insert(stage, parse_count()?).is_some()
            } else if OPEN_STATES.contains(label) {
                out.states.insert((*label).to_owned(), parse_count()?).is_some()
            } else {
                continue;
            };
            if duplicate {
                return Err(format!("Duplicate open count for {label}"));
            }
        }
    }
    if !(open_seen && closed_seen && open_header) {
        return Err("Expected Open table and Closed section".into());
    }
    let displayed = total_open.ok_or("Missing Total open row")?;
    let actual = out.issues.values().filter(|issue| issue.is_some()).count();
    if displayed != actual {
        return Err(format!("Total open is {displayed}, but the index has {actual} unique open IDs"));
    }
    Ok(out)
}

fn metadata<'a>(lines: &mut impl Iterator<Item = &'a str>, key: &str) -> Result<&'a str> {
    let prefix = format!("**{key}** ");
    lines.next().and_then(|line| line.strip_prefix(&prefix))
        .filter(|value| !value.trim().is_empty())
        .ok_or_else(|| format!("missing {key}"))
}

const DIRECTORY: &str = "markdowns/issues";
const ARCHIVE_HEADING: &str = "## Daily archives";
const NAVIGATION: &str = "[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)";
const DETAILS: [(&str, &str, &str); 3] = [
    ("repair.md", "# Repair", "[Repair](repair.md)"),
    ("review.md", "# Review", "[Review](review.md)"),
    ("verification.md", "# Verification", "[Verification](verification.md)"),
];

#[derive(PartialEq, Eq)]
struct IssueDates {
    closed: Option<String>,
    archive: Option<String>,
    earlier: Vec<String>,
}

#[derive(PartialEq, Eq)]
pub(super) struct Issue {
    stage: u32,
    open: Option<OpenIssue>,
    dates: IssueDates,
    pub(super) overview: String,
    pub(super) details: [String; 3],
}

fn cell(value: &str) -> bool {
    !value.contains('|') && !value.chars().any(char::is_control)
}

fn issue_dates<'a>(
    lines: &mut std::iter::Peekable<impl Iterator<Item = &'a str>>,
    state: &str,
) -> Result<IssueDates> {
    let (closed, archive) = if state == "Closed" {
        let closed = metadata(lines, "Closed UTC")?;
        let archive = metadata(lines, "Archive UTC")?;
        archive::date::validate(archive)?;
        if closed != "Unknown" {
            archive::date::validate(closed)?;
            if closed != archive {
                return Err("Archive UTC must equal the verified Closed UTC".into());
            }
        }
        (Some(closed.to_owned()), Some(archive.to_owned()))
    } else {
        (None, None)
    };

    let mut earlier = Vec::new();
    if lines.peek().is_some_and(|line| line.starts_with("**Earlier archives**")) {
        let mut seen = BTreeSet::new();
        for day in metadata(lines, "Earlier archives")?.split(", ") {
            archive::date::validate(day)?;
            if archive.as_deref().is_some_and(|current| day >= current) || !seen.insert(day) {
                return Err(format!("Conflicting or duplicate Earlier archives date {day}"));
            }
            earlier.push(day.to_owned());
        }
    }
    Ok(IssueDates { closed, archive, earlier })
}

fn overview(text: &str, id: &str) -> Result<(u32, Option<OpenIssue>, IssueDates)> {
    let mut lines = text.lines().map(str::trim).filter(|line| !line.is_empty()).peekable();
    let title = lines.next()
        .and_then(|line| line.strip_prefix(format!("# {id} — ").as_str()))
        .filter(|title| !title.is_empty() && cell(title) && !title.contains(['[', ']']))
        .ok_or("missing or invalid matching issue heading")?;
    if lines.next() != Some("[Issue register](../../issues.md)") {
        return Err("missing issue register link".into());
    }
    let issue_stage = stage(metadata(&mut lines, "Stage")?).ok_or("invalid Stage")?;
    let state = metadata(&mut lines, "State")?;
    let owner = metadata(&mut lines, "Owner")?;
    if !cell(owner) {
        return Err("invalid Owner".into());
    }
    let open = if state == "Closed" {
        None
    } else {
        if !OPEN_STATES.contains(&state) {
            return Err("invalid State".into());
        }
        let next = metadata(&mut lines, "Next")?;
        if !cell(next) {
            return Err("invalid Next".into());
        }
        Some(OpenIssue {
            title: title.into(),
            owner: owner.into(),
            state: state.into(),
            next: next.into(),
        })
    };
    let dates = issue_dates(&mut lines, state)?;
    let mut sections = PAGE_SECTIONS.into_iter().peekable();
    let mut content = false;
    let mut seen_heading = false;
    let mut links = [lines.next_if_eq(&NAVIGATION).is_some(); 3];
    let mut related = false;
    for line in lines {
        if let Some(heading) = line.strip_prefix("## ") {
            let related_tail = heading == "Related records" && sections.peek().is_none() && !related;
            if (seen_heading && !content) || (!related_tail && sections.next() != Some(heading)) {
                return Err(format!("empty or unexpected issue section {heading}"));
            }
            related |= related_tail;
            content = false;
            seen_heading = true;
        } else if !seen_heading || line.starts_with("# ") ||
            ["**Stage**", "**State**", "**Owner**", "**Next**", "**Closed UTC**",
                "**Archive UTC**", "**Earlier archives**"].iter().any(|key| line.starts_with(*key)) {
            return Err("unexpected text or duplicate metadata outside the issue sections".into());
        } else {
            let navigation_only = line.split(" · ")
                .all(|part| DETAILS.iter().any(|(_, _, link)| part == *link));
            content |= related || !navigation_only;
            for (found, (_, _, link)) in links.iter_mut().zip(DETAILS) {
                *found |= line.contains(link);
            }
        }
    }
    if sections.next().is_some() || !content {
        return Err("missing or empty required issue section".into());
    }
    if !links.into_iter().all(|found| found) {
        return Err("missing Repair, Review or Verification link".into());
    }
    Ok((issue_stage, open, dates))
}

fn directory(root: &Path, relative: &str) -> Result<std::path::PathBuf> {
    let mut dir = root.to_path_buf();
    for part in relative.split('/') {
        dir.push(part);
        let meta = fs::symlink_metadata(&dir)
            .map_err(|error| format!("{}: {error}", dir.display()))?;
        if linked(&meta) || !meta.is_dir() {
            return Err(format!("Expected an ordinary directory: {}", dir.display()));
        }
    }
    Ok(dir)
}

fn load(root: &Path, id: &str) -> Result<Issue> {
    if !folder_id(id) {
        return Err(format!("Invalid issue ID {id}"));
    }
    let base = format!("{DIRECTORY}/{id}");
    let dir = directory(root, &base)?;
    for entry in fs::read_dir(dir).map_err(|e| format!("{id}: {e}"))? {
        let entry = entry.map_err(|e| format!("{id}: {e}"))?;
        if !matches!(entry.file_name().to_str(), Some("README.md" | "repair.md" | "review.md" | "verification.md")) {
            return Err(format!("{id}: unexpected issue file {}", entry.path().display()));
        }
    }
    let overview_text = read(root, &format!("{base}/README.md"))?;
    let (stage, open, dates) = overview(&overview_text, id).map_err(|error| format!("{id}: {error}"))?;
    let mut details = [String::new(), String::new(), String::new()];
    for (content, (name, heading, _)) in details.iter_mut().zip(DETAILS) {
        *content = read(root, &format!("{base}/{name}"))?;
        let mut lines = content.lines().map(str::trim).filter(|line| !line.is_empty());
        if lines.next() != Some(heading) || lines.next() != Some("[Overview](README.md)") ||
            lines.next().is_none()
        {
            return Err(format!("{id}/{name}: expected heading, overview backlink and details"));
        }
    }
    Ok(Issue { stage, open, dates, overview: overview_text, details })
}

pub(super) type Issues = BTreeMap<String, Issue>;

pub(super) fn load_all(root: &Path) -> Result<Issues> {
    let mut issues = BTreeMap::new();
    for entry in fs::read_dir(directory(root, DIRECTORY)?).map_err(|e| e.to_string())? {
        let name = entry.map_err(|e| e.to_string())?.file_name();
        if name == "archive" {
            directory(root, "markdowns/issues/archive")?;
            continue;
        }
        let id = name.to_str().filter(|id| folder_id(id))
            .ok_or_else(|| format!("Unexpected entry in issue directory: {}", name.to_string_lossy()))?;
        issues.insert(id.to_owned(), load(root, id)?);
    }
    Ok(issues)
}

impl Issue {
    pub(super) fn row(&self, id: &str) -> Option<String> {
        let issue = self.open.as_ref()?;
        Some(format!("| {id} | [{}](issues/{id}/README.md) | {} | {} | {} |",
            issue.title, issue.owner, issue.state, issue.next))
    }

    pub(super) fn context(&self, id: &str) -> Option<String> {
        let mut body = self.row(id)?;
        write!(body, "\n\nREADME.md {}\n\n{}", digest(self.overview.as_bytes()), self.overview).unwrap();
        for ((name, _, _), text) in DETAILS.into_iter().zip(&self.details) {
            write!(body, "\n\n{name} {}\n\n{text}", digest(text.as_bytes())).unwrap();
        }
        Some(body)
    }

    pub(super) fn document(&self) -> Value {
        json!({"overview": &self.overview, "repair": &self.details[0],
            "review": &self.details[1], "verification": &self.details[2],
            "closed_utc": &self.dates.closed, "archive_utc": &self.dates.archive,
            "earlier_archives": &self.dates.earlier})
    }
}

pub(super) fn into_archive_input(issue: Issue) -> ([String; 4], Option<String>, Vec<String>) {
    let [repair, review, verification] = issue.details;
    ([issue.overview, repair, review, verification], issue.dates.archive, issue.dates.earlier)
}

fn previous_archive_section(expected: &str) -> Option<String> {
    let (prefix, last) = expected.strip_suffix('\n')?.rsplit_once('\n')?;
    // The renderer marks today's link as provisional and rejects future days.
    // A final link without that marker therefore belongs to an earlier UTC day.
    let (day, target) = last.strip_prefix("- [")?.split_once(" UTC](issues/archive/")?;
    if target.strip_suffix(".zip)")? != day {
        return None;
    }
    Some(format!("{prefix}\n- [{day} UTC (provisional through {day} UTC)](issues/archive/{day}.zip)\n"))
}

fn check_archive_section(index: &str, expected: String) -> Result<String> {
    let actual = index.lines()
        .skip_while(|line| line.trim() != ARCHIVE_HEADING)
        .collect::<Vec<_>>().join("\n");
    let actual = actual.trim_end_matches('\n');
    if actual == expected.trim_matches('\n') {
        return Ok(expected);
    }
    if let Some(previous) = previous_archive_section(&expected)
        && actual == previous.trim_end_matches('\n')
    {
        return Ok(previous);
    }
    Err("Daily archives section differs from published archives".into())
}

fn summary(issues: &Issues) -> (BTreeMap<u32, usize>, BTreeMap<String, usize>, usize) {
    let mut stages = BTreeMap::new();
    let mut states: BTreeMap<_, _> = OPEN_STATES.into_iter().map(|state| (state.to_owned(), 0)).collect();
    let mut closed = 0;
    for issue in issues.values() {
        let count = stages.entry(issue.stage).or_insert(0);
        if let Some(open) = &issue.open {
            *count += 1;
            *states.get_mut(&open.state).expect("validated state") += 1;
        } else {
            closed += 1;
        }
    }
    (stages, states, closed)
}

pub(super) fn checked(root: &Path, index: &str) -> Result<Issues> {
    let register = register(index)?;
    let issues = load_all(root)?;
    for (id, row) in &register.issues {
        let issue = issues.get(id).ok_or_else(|| format!("Missing issue folder {id}"))?;
        if row != &issue.open {
            return Err(format!("{id}: issue folder and index disagree on open state, title, owner, state or next check"));
        }
    }
    for id in issues.keys() {
        if !register.issues.contains_key(id) {
            return Err(format!("Issue folder {id} is absent from the index"));
        }
    }
    let (stages, states, _) = summary(&issues);
    if register.stages != stages || register.states != states {
        return Err("Open stage or state totals differ from issue folders".into());
    }
    let archives = check_archive_section(index, archive::index_section(root)?)?;
    if index != render_index(&issues, &archives) {
        return Err("Issue index differs from the generated presentation. Run generate-issue-index.".into());
    }
    Ok(issues)
}

fn watch_archive_link_matches(index: &str, day: &str, today: &str) -> bool {
    let mut lines = index.lines();
    if !lines.any(|line| line == ARCHIVE_HEADING) {
        return false;
    }
    let mut links = lines.filter(|line| !line.is_empty()).peekable();
    let mut previous = "";
    let mut found = false;
    while let Some(link) = links.next() {
        let Some(date) = link.split_once("](issues/archive/")
            .and_then(|(_, path)| path.strip_suffix(".zip)"))
        else {
            return false;
        };
        if date <= previous || date > today || archive::date::validate(date).is_err() {
            return false;
        }
        let historical = format!("- [{date} UTC](issues/archive/{date}.zip)");
        let provisional = format!(
            "- [{date} UTC (provisional through {date} UTC)](issues/archive/{date}.zip)"
        );
        let valid = if date == today {
            link == provisional
        } else {
            link == historical || (links.peek().is_none() && link == provisional)
        };
        if !valid {
            return false;
        }
        found |= date == day;
        previous = date;
    }
    found
}

fn folder_revision(issue: &Issue, baseline: Option<(usize, &str)>) -> String {
    let mut hashes = String::new();
    writeln!(hashes, "{}", digest(issue.overview.as_bytes())).unwrap();
    for (index, page) in issue.details.iter().enumerate() {
        let body = baseline.filter(|&(phase, _)| phase == index)
            .map_or(page.as_str(), |(_, body)| body);
        writeln!(hashes, "{}", digest(body.as_bytes())).unwrap();
    }
    digest(hashes.as_bytes())
}

fn substantive_addition(text: &str) -> bool {
    let mut substantive = false;
    if text.chars().any(|ch| ch.is_control() && !matches!(ch, '\t' | '\r' | '\n')) {
        return false;
    }
    for line in text.lines().map(str::trim) {
        if line.starts_with("# ") || line == "[Overview](README.md)"
            || ["**Stage**", "**State**", "**Owner**", "**Next**", "**Closed UTC**",
                "**Archive UTC**", "**Earlier archives**"].iter().any(|prefix| line.starts_with(prefix))
        {
            return false;
        }
        let words = line.trim_matches(|ch: char| !ch.is_alphanumeric());
        if !line.starts_with(['#', '[']) && words.chars().any(char::is_alphabetic)
            && !["unknown", "pending", "todo", "tbd", "none", "n/a"]
                .iter().any(|placeholder| words.eq_ignore_ascii_case(placeholder))
        {
            substantive = true;
        }
    }
    substantive
}

pub(super) fn issue_phase(root: &Path, id: &str, phase: &str, baseline: Option<&str>) -> Result<Value> {
    let index = match phase {
        "repair" => 0,
        "review" => 1,
        "verification" => 2,
        _ => return Err("Expected phase repair, review or verification".into()),
    };
    let issue = load(root, id)?;
    if issue.open.is_none() {
        return Err(format!("{id}: issue phase requires an open issue"));
    }
    let path = format!("{DIRECTORY}/{id}/{}", DETAILS[index].0);
    let page = &issue.details[index];
    let revision = folder_revision(&issue, None);
    let Some(baseline) = baseline else {
        return Ok(json!({"baseline":format!("v1:{id}:{phase}:{}:{revision}", page.len()), "path": path}));
    };

    let fields: Vec<_> = baseline.split(':').collect();
    let ["v1", bound_id, bound_phase, bytes, expected] = fields.as_slice() else {
        return Err("Malformed issue baseline".into());
    };
    if *bound_id != id || *bound_phase != phase {
        return Err("Issue baseline belongs to a different issue or phase".into());
    }
    let length = bytes.parse::<usize>().ok().filter(|n| n.to_string() == *bytes)
        .ok_or("Malformed issue baseline length")?;
    if expected.len() != 64 || !expected.bytes().all(|b| matches!(b, b'0'..=b'9' | b'A'..=b'F')) {
        return Err("Malformed issue baseline revision".into());
    }
    let original = page.get(..length).ok_or("Assigned file no longer preserves its baseline")?;
    if folder_revision(&issue, Some((index, original))) != *expected {
        return Err("Assigned file baseline or other issue records changed".into());
    }
    let addition = &page[length..];
    if !(original.ends_with('\n') || addition.starts_with(['\r', '\n']))
        || !substantive_addition(addition)
    {
        return Err("Append a substantive record to the assigned issue phase file".into());
    }
    Ok(json!({"revision": revision, "path": path}))
}

pub(crate) fn watch_inputs(root: &Path, id: &str) -> Result<(String, bool, bool, bool)> {
    let issue = load(root, id)?;
    let today = issue.dates.archive.as_ref().map(|_| archive::date::today()).transpose()?;
    let index_matches = read(root, REGISTER).is_ok_and(|index| {
        register(&index).is_ok_and(|register| register.issues.get(id) == Some(&issue.open))
            && issue.row(id).is_none_or(|row| {
                index.lines()
                    .skip_while(|line| line.trim() != "## Open")
                    .skip(1)
                    .take_while(|line| !line.trim_start().starts_with("## "))
                    .any(|line| line == row)
            })
            && issue.dates.archive.as_deref().zip(today.as_deref())
                .is_none_or(|(day, today)| watch_archive_link_matches(&index, day, today))
    });
    let closed = issue.open.is_none();
    let archive_matches = match issue.dates.archive.as_deref() {
        Some(day) => archive::watch_matches(root, id, day, &issue.overview, &issue.details)?,
        None => true,
    };
    Ok((folder_revision(&issue, None), closed, index_matches, archive_matches))
}

pub(super) fn check_entry(root: &Path, index: &str, id: &str) -> Result<Issue> {
    let register = register(index)?;
    let row = register.issues.get(id).ok_or_else(|| format!("Untracked issue {id}"))?;
    let issue = load(root, id)?;
    if row != &issue.open {
        return Err(format!("{id}: issue folder and index disagree"));
    }
    Ok(issue)
}

pub fn check(root: &Path) -> Result<Value> {
    let index = read(root, REGISTER)?;
    let issues = checked(root, &index)?;
    let (stages, states, closed) = summary(&issues);
    let stages: BTreeMap<_, _> = stages.into_iter().map(|(n, count)| (format!("Stage {n}"), count)).collect();
    Ok(json!({"open": issues.len() - closed, "closed": closed, "stages": stages, "states": states}))
}

pub fn generate(root: &Path) -> Result<String> {
    let issues = load_all(root)?;
    let archives = archive::index_section(root)?;
    Ok(render_index(&issues, &archives))
}

fn render_index(issues: &Issues, archives: &str) -> String {
    let (stages, states, closed) = summary(issues);
    let mut text = String::from("# WRECKSHOP issues\n\n## Stage progress\n\n| Stage | Open |\n| --- | ---: |\n");
    for (stage, count) in stages {
        writeln!(text, "| Stage {stage} | {count} |").unwrap();
    }
    text.push_str("\n| Open state | Count |\n| --- | ---: |\n");
    for state in OPEN_STATES {
        writeln!(text, "| {state} | {} |", states[state]).unwrap();
    }
    writeln!(text, "| **Total open** | **{}** |", issues.len() - closed).unwrap();
    text.push_str("\n## Open\n\n| ID | Title | Owner | State | Next check |\n| --- | --- | --- | --- | --- |\n");
    for (id, issue) in issues {
        if let Some(row) = issue.row(id) {
            writeln!(text, "{row}").unwrap();
        }
    }
    text.push_str("\n## Closed\n");
    let links: Vec<_> = issues.iter().filter(|(_, issue)| issue.open.is_none())
        .map(|(id, _)| format!("[{id}](issues/{id}/README.md)")).collect();
    if !links.is_empty() {
        text.push('\n');
        for group in links.chunks(8) {
            writeln!(text, "- {}", group.join(" · ")).unwrap();
        }
    }
    if !archives.is_empty() {
        text.push('\n');
        text.push_str(archives.trim_matches('\n'));
        text.push('\n');
    }
    text
}
