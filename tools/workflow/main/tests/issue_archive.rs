mod support;

use std::{
    collections::BTreeMap,
    fs,
    time::{SystemTime, UNIX_EPOCH},
};
use support::{COD, Fixture};

const ARCHIVE: &str = "archive-issues";
const CHECK: &str = "check-issue-archives";
const FIRST: &str = "2020-01-02";
const SECOND: &str = "2020-01-03";
const FIRST_ID: &str = "WS-651";
const SECOND_ID: &str = "WS-652";
const FILES: [&str; 4] = ["README.md", "repair.md", "review.md", "verification.md"];

fn issue(
    fixture: &Fixture,
    id: &str,
    closed: Option<(&str, &str)>,
    earlier: Option<&str>,
) -> BTreeMap<String, Vec<u8>> {
    let (state, dates) = match closed {
        Some((closed, archive)) => (
            "Closed",
            format!("**Closed UTC** {closed}\n**Archive UTC** {archive}\n"),
        ),
        None => ("Review", "**Next** Review the retained original\n".into()),
    };
    let earlier = earlier.map_or_else(String::new, |days| format!("**Earlier archives** {days}\n"));
    let overview = format!(
        "# {id} — Archive fixture\n\n[Issue register](../../issues.md)\n\n\
         **Stage** Stage 1\n**State** {state}\n**Owner** Testing\n{dates}{earlier}\n\
         ## Finding\nAn original symptom.\n\n\
         ## Repair and review\nOriginal UTF-8 repair evidence retained.\n\
         [Repair](repair.md) · [Review](review.md)\n\n\
         ## Verification\nOriginal observation retained.\n[Verification](verification.md)\n\n\
         ## History\n- 2020-01-02: Original record.\n"
    );
    let details = [
        overview,
        "# Repair\n\n[Overview](README.md)\n\n2020-01-02 — Exact repair.\r\n".into(),
        "# Review\n\n[Overview](README.md)\n\n2020-01-02 — Exact review.\n".into(),
        "# Verification\n\n[Overview](README.md)\n\n2020-01-02 — Exact verification.\n".into(),
    ];
    FILES.into_iter().zip(details).map(|(file, body)| {
        let entry = format!("{id}/{file}");
        fixture.put(&format!("markdowns/issues/{entry}"), &body);
        (entry, body.into_bytes())
    }).collect()
}

fn zip_path(day: &str) -> String {
    format!("markdowns/issues/archive/{day}.zip")
}

fn zip_bytes(fixture: &Fixture, day: &str) -> Vec<u8> {
    fs::read(fixture.0.join(zip_path(day))).unwrap()
}

fn pad_closed_metadata(fixture: &Fixture, id: &str, pages: &mut BTreeMap<String, Vec<u8>>) {
    let entry = format!("{id}/README.md");
    let bytes = pages.get_mut(&entry).unwrap();
    let original = std::str::from_utf8(bytes).unwrap();
    let padded = original
        .replace("**State** Closed\n", "\t**State** Closed  \n")
        .replace("**Closed UTC** Unknown\n", "  **Closed UTC** Unknown\t\n")
        .replace("**Archive UTC** ", "\t**Archive UTC** ");
    assert_ne!(padded, original);
    fixture.put(&format!("markdowns/issues/{entry}"), &padded);
    *bytes = padded.into_bytes();
}

fn rendered_index(fixture: &Fixture) -> String {
    let output = fixture.out(COD, &["generate-issue-index"]);
    assert!(output.status.success(), "{output:?}");
    String::from_utf8(output.stdout).unwrap()
}

fn u16_at(bytes: &[u8], offset: usize) -> usize {
    u16::from_le_bytes(bytes[offset..offset + 2].try_into().unwrap()).into()
}

fn u32_at(bytes: &[u8], offset: usize) -> usize {
    u32::from_le_bytes(bytes[offset..offset + 4].try_into().unwrap()) as usize
}

// Read central directory records independently of the implementation's ZIP decoder.
// The admitted fixtures are small, single-disk archives.
fn entries(zip: &[u8]) -> BTreeMap<String, Vec<u8>> {
    let end = zip.windows(4).rposition(|sig| sig == b"PK\x05\x06").unwrap();
    let mut central = u32_at(zip, end + 16);
    let mut entries = BTreeMap::new();
    for _ in 0..u16_at(zip, end + 10) {
        assert_eq!(&zip[central..central + 4], b"PK\x01\x02");
        let local = u32_at(zip, central + 42);
        assert_eq!(&zip[local..local + 4], b"PK\x03\x04");
        let name_len = u16_at(zip, central + 28);
        let name = std::str::from_utf8(&zip[central + 46..central + 46 + name_len]).unwrap();
        let start = local + 30 + u16_at(zip, local + 26) + u16_at(zip, local + 28);
        let packed = &zip[start..start + u32_at(zip, central + 20)];
        let content = match u16_at(zip, central + 10) {
            0 => packed.to_vec(),
            8 => miniz_oxide::inflate::decompress_to_vec(packed).unwrap(),
            method => panic!("Unexpected ZIP compression method {method}"),
        };
        assert!(entries.insert(name.to_owned(), content).is_none(), "Duplicate name {name}");
        central += 46 + name_len + u16_at(zip, central + 30) + u16_at(zip, central + 32);
    }
    entries
}

fn utc_day() -> String {
    utc_day_before(0)
}

fn utc_day_before(days: u64) -> String {
    let unix_days = SystemTime::now().duration_since(UNIX_EPOCH).unwrap().as_secs() / 86_400;
    let mut remaining = unix_days.checked_sub(days).unwrap();
    let mut year = 1970;
    let leap = |year: u64| year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
    while remaining >= 365 + leap(year) as u64 {
        remaining -= 365 + leap(year) as u64;
        year += 1;
    }
    let months = [31, 28 + leap(year) as u64, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    for (index, days) in months.into_iter().enumerate() {
        if remaining < days {
            return format!("{year:04}-{:02}-{:02}", index + 1, remaining + 1);
        }
        remaining -= days;
    }
    unreachable!("UTC day outside the Gregorian year")
}

#[test]
fn catches_up_two_finished_days_with_exact_files_and_stable_links() {
    let f = Fixture::new();
    let previous_day = utc_day_before(1);
    let first = issue(&f, FIRST_ID, Some((FIRST, FIRST)), None);
    let second = issue(&f, SECOND_ID, Some((&previous_day, &previous_day)), None);
    issue(&f, "WS-653", None, None);

    // Leave Fixture's legacy index in place during archive creation.
    f.ok(COD, &[ARCHIVE]);
    let first_zip = zip_bytes(&f, FIRST);
    let second_zip = zip_bytes(&f, &previous_day);
    assert_eq!(entries(&first_zip), first);
    assert_eq!(entries(&second_zip), second);
    assert_eq!(fs::read_dir(f.0.join("markdowns/issues/archive")).unwrap().count(), 2);

    let index = rendered_index(&f);
    assert_eq!(index.matches("## Daily archives").count(), 1);
    for day in [FIRST, previous_day.as_str()] {
        let link = format!("(issues/archive/{day}.zip)");
        assert_eq!(index.matches(&link).count(), 1);
        let row = index.lines().find(|line| line.contains(&link)).unwrap();
        assert!(!row.to_ascii_lowercase().contains("provisional"), "{row}");
    }
    f.put("markdowns/issues.md", &index);
    f.ok(COD, &[CHECK]);
    f.ok(COD, &["check-issues"]);
    f.ok(COD, &[ARCHIVE]);
    assert_eq!(zip_bytes(&f, FIRST), first_zip);
    assert_eq!(zip_bytes(&f, &previous_day), second_zip);
    assert_eq!(rendered_index(&f), index);

    let index_path = "markdowns/issues.md";
    let last_row = format!("- [{previous_day} UTC](issues/archive/{previous_day}.zip)");
    let provisional = format!(
        "- [{previous_day} UTC (provisional through {previous_day} UTC)](issues/archive/{previous_day}.zip)"
    );
    assert_eq!(index.lines().last(), Some(last_row.as_str()));
    assert_eq!(index.matches(&last_row).count(), 1);
    let prior_index = index.replace(&last_row, &provisional);
    f.put(index_path, &prior_index);
    f.ok(COD, &["check-issues"]);
    assert_eq!(rendered_index(&f).as_bytes(), index.as_bytes());
    assert_eq!(fs::read(f.0.join(index_path)).unwrap(), prior_index.as_bytes());
    assert_eq!(zip_bytes(&f, FIRST), first_zip);
    assert_eq!(zip_bytes(&f, &previous_day), second_zip);

    let early_label = format!("[{FIRST} UTC]");
    let early_provisional = format!("[{FIRST} UTC (provisional through {FIRST} UTC)]");
    let early_link = format!("(issues/archive/{FIRST}.zip)");
    let last_link = format!("(issues/archive/{previous_day}.zip)");
    let through = format!("(provisional through {previous_day} UTC)");
    let wrong_day = format!("(provisional through {FIRST} UTC)");
    let extra_words = format!("{provisional} extra");
    for (source, before, replacement) in [
        (index.as_str(), early_label.as_str(), early_provisional.as_str()),
        (prior_index.as_str(), early_label.as_str(), early_provisional.as_str()),
        (prior_index.as_str(), early_link.as_str(), "(issues/archive/2020-01-04.zip)"),
        (prior_index.as_str(), last_link.as_str(), "(issues/archive/2020-01-04.zip)"),
        (prior_index.as_str(), through.as_str(), wrong_day.as_str()),
        (prior_index.as_str(), through.as_str(), "(provisional through 2020-02-30 UTC)"),
        (prior_index.as_str(), through.as_str(), "(provisional archived)"),
        (prior_index.as_str(), provisional.as_str(), extra_words.as_str()),
    ] {
        assert_eq!(source.matches(before).count(), 1, "invalid mutation anchor: {before}");
        let wrong = source.replace(before, replacement);
        assert_ne!(wrong, source);
        f.put(index_path, &wrong);
        f.no(COD, &["check-issues"], "Daily archives section differs from published archives");
    }
}

#[test]
fn accumulates_the_provisional_day_and_admits_explicit_unknown_date_today() {
    let f = Fixture::new();
    let today = utc_day();
    let mut active = issue(&f, FIRST_ID, Some(("Unknown", &today)), None);
    pad_closed_metadata(&f, FIRST_ID, &mut active);
    let finished = issue(&f, SECOND_ID, Some((FIRST, FIRST)), None);
    assert!(rendered_index(&f).contains("[WS-651](issues/WS-651/README.md)"));
    f.ok(COD, &[ARCHIVE]);
    assert_eq!(entries(&zip_bytes(&f, &today)), active);
    let finished_zip = zip_bytes(&f, FIRST);

    active.extend(issue(&f, "WS-653", Some((&today, &today)), None));
    f.ok(COD, &[ARCHIVE]);
    let active_zip = zip_bytes(&f, &today);
    assert_eq!(entries(&active_zip), active);
    assert_eq!(entries(&finished_zip), finished);
    assert_eq!(zip_bytes(&f, FIRST), finished_zip);
    let index = rendered_index(&f);
    let link = format!("(issues/archive/{today}.zip)");
    assert_eq!(index.matches(&link).count(), 1);
    let row = index.lines().find(|line| line.contains(&link)).unwrap();
    assert_eq!(row, format!("- [{today} UTC (provisional through {today} UTC)]{link}"));
    f.put("markdowns/issues.md", &index);
    f.ok(COD, &[CHECK]);
    f.ok(COD, &[ARCHIVE]);
    assert_eq!(zip_bytes(&f, &today), active_zip);
}

#[test]
fn refuses_fabricated_admission_mismatched_dates_and_missing_archive_date() {
    let f = Fixture::new();
    let mut historical = issue(&f, FIRST_ID, Some(("Unknown", FIRST)), None);
    pad_closed_metadata(&f, FIRST_ID, &mut historical);
    assert!(rendered_index(&f).contains("[WS-651](issues/WS-651/README.md)"));
    let reason = format!(
        "{FIRST_ID}: first archive admission for Unknown Closed UTC must use {}, not {FIRST}",
        utc_day()
    );
    for command in [ARCHIVE, CHECK] {
        f.no(COD, &[command], &reason);
        assert!(!f.0.join(zip_path(FIRST)).exists());
    }

    for (metadata, reason) in [
        ((FIRST, SECOND), "Archive UTC must equal the verified Closed UTC"),
        ((FIRST, "2020-02-30"), "Invalid archive day \"2020-02-30\""),
    ] {
        issue(&f, FIRST_ID, Some(metadata), None);
        f.no(COD, &[ARCHIVE], reason);
        assert!(!f.0.join(zip_path(FIRST)).exists());
        assert!(!f.0.join(zip_path(SECOND)).exists());
    }

    issue(&f, FIRST_ID, Some((FIRST, FIRST)), None);
    let path = format!("markdowns/issues/{FIRST_ID}/README.md");
    let current = fs::read_to_string(f.0.join(&path)).unwrap();
    f.put(&path, &current.replace("**Archive UTC** 2020-01-02\n", ""));
    f.no(COD, &[ARCHIVE], "missing Archive UTC");
    assert!(!f.0.join(zip_path(FIRST)).exists());

    f.put(&path, &current);
    f.ok(COD, &[ARCHIVE]);
    f.ok(COD, &[CHECK]);
}

#[test]
fn reopened_issue_retains_both_finished_snapshots_without_archiving_open_bytes() {
    let f = Fixture::new();
    let first = issue(&f, FIRST_ID, Some((FIRST, FIRST)), None);
    f.ok(COD, &[ARCHIVE]);
    let first_zip = zip_bytes(&f, FIRST);

    let second = issue(&f, FIRST_ID, Some((SECOND, SECOND)), Some(FIRST));
    f.ok(COD, &[ARCHIVE]);
    let second_zip = zip_bytes(&f, SECOND);

    issue(&f, FIRST_ID, None, Some("2020-01-02, 2020-01-03"));
    f.put("markdowns/issues/WS-651/verification.md",
          "# Verification\n\n[Overview](README.md)\n\nNew proof pending.\n");
    f.ok(COD, &[ARCHIVE]);
    f.ok(COD, &[CHECK]);
    assert_eq!(zip_bytes(&f, FIRST), first_zip);
    assert_eq!(zip_bytes(&f, SECOND), second_zip);
    assert_eq!(entries(&first_zip), first);
    assert_eq!(entries(&second_zip), second);
    assert!(!f.0.join(zip_path(&utc_day())).exists());
    assert!(rendered_index(&f).contains("| WS-651 |"));
}

fn replace_entry_name(zip: &mut [u8], before: &[u8], after: &[u8]) {
    assert_eq!(before.len(), after.len());
    let offsets: Vec<_> = zip.windows(before.len()).enumerate().filter_map(|(offset, name)| {
        (name == before).then_some(offset)
    }).collect();
    assert_eq!(offsets.len(), 2, "expected local and central entry names");
    for offset in offsets {
        zip[offset..offset + after.len()].copy_from_slice(after);
    }
}

#[test]
fn refuses_duplicate_unsafe_corrupt_and_mismatched_finished_archives_without_rewriting() {
    let f = Fixture::new();
    issue(&f, FIRST_ID, Some((FIRST, FIRST)), None);
    f.ok(COD, &[ARCHIVE]);
    let relative = zip_path(FIRST);
    let path = f.0.join(&relative);
    let original = fs::read(&path).unwrap();

    let mut duplicate = original.clone();
    replace_entry_name(&mut duplicate, b"WS-651/repair.md", b"WS-651/review.md");
    let mut unsafe_path = original.clone();
    replace_entry_name(&mut unsafe_path, b"WS-651/repair.md", b"../xxx/repair.md");
    let mut corrupt = original.clone();
    corrupt.truncate(corrupt.len() - 12);

    for (mutated, reason) in [
        (duplicate, "Unordered or duplicate issue ZIP member"),
        (unsafe_path, "Invalid issue archive ID"),
        (corrupt, "Invalid issue ZIP footer"),
    ] {
        fs::write(&path, &mutated).unwrap();
        f.no(COD, &[CHECK], reason);
        assert_eq!(fs::read(&path).unwrap(), mutated);
        f.no(COD, &[ARCHIVE], reason);
        assert_eq!(fs::read(&path).unwrap(), mutated);
    }

    fs::write(&path, &original).unwrap();
    f.ok(COD, &[CHECK]);
    let wrong_day = f.0.join(zip_path(SECOND));
    fs::rename(&path, &wrong_day).unwrap();
    f.no(COD, &[CHECK], "WS-651 does not identify a closed snapshot of this day");
    assert_eq!(fs::read(&wrong_day).unwrap(), original);
    fs::rename(wrong_day, &path).unwrap();

    f.put("markdowns/issues/WS-651/review.md",
          "# Review\n\n[Overview](README.md)\n\nConflicting closed bytes.\n");
    for command in [CHECK, ARCHIVE] {
        f.no(COD, &[command], "current text differs from archived member WS-651/review.md");
    }
    assert_eq!(fs::read(&path).unwrap(), original);
}
