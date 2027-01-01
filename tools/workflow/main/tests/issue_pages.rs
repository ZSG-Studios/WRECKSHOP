mod support;

use support::{CASE, CLA, COD, FILE, Fixture, ID, QUEUE};

const REPAIR: &str = "markdowns/issues/WS-651/repair.md";
const REVIEW: &str = "markdowns/issues/WS-651/review.md";
const VERIFICATION: &str = "markdowns/issues/WS-651/verification.md";
const OTHER_REVIEW: &str = "markdowns/issues/WS-652/review.md";

fn page(id: &str, title: &str, stage: &str, state: &str) -> String {
    let lifecycle = if state == "Closed" {
        "**Closed UTC** 2024-03-01\n**Archive UTC** 2024-03-01\n"
    } else {
        "**Next** Repeat the focused check on release\n"
    };
    format!(
        "# {id} — {title}\n\n[Issue register](../../issues.md)\n\n\
         **Stage** {stage}\n**State** {state}\n**Owner** Testing\n{lifecycle}\n\
         ## Finding\nOriginal symptom.\n\n\
         ## Repair and review\nOriginal repair recorded.\n[Repair](repair.md) · [Review](review.md)\n\n\
         ## Verification\nOriginal verification recorded.\n[Verification](verification.md)\n\n\
         ## History\n- 2027-01-01: Recorded.\n"
    )
}

fn detail(heading: &str, text: &str) -> String {
    format!("# {heading}\n\n[Overview](README.md)\n\n{text}\n")
}

fn index(f: &Fixture) -> String {
    let output = f.out(COD, &["generate-issue-index"]);
    assert!(output.status.success(), "{output:?}");
    String::from_utf8(output.stdout).unwrap()
}

fn issue_fixture() -> Fixture {
    let f = Fixture::new();
    for (id, title, stage, state) in [
        (ID, "An open issue", "Stage 1", "Repairing"),
        ("WS-652", "Another open issue", "Stage 1", "Review"),
        ("WS-653", "A closed issue", "Stage 2", "Closed"),
        ("WS-654", "Another closed issue", "Stage 1", "Closed"),
    ] {
        let base = format!("markdowns/issues/{id}");
        let mut overview = page(id, title, stage, state);
        if id == "WS-654" {
            overview.push_str("\n## Related records\n\n[Review](review.md)\n");
        }
        f.put(&format!("{base}/README.md"), &overview);
        for (filename, heading) in [
            ("repair", "Repair"),
            ("review", "Review"),
            ("verification", "Verification"),
        ] {
            f.put(&format!("{base}/{filename}.md"), &detail(heading, "Unknown."));
        }
    }
    f.put("markdowns/issues.md", &index(&f));
    f
}

#[test]
fn generates_the_index_and_reads_open_and_closed_folders() {
    let f = issue_fixture();
    let rendered = index(&f);
    assert_eq!(rendered, index(&f));
    assert!(rendered.contains("| WS-651 | [An open issue](issues/WS-651/README.md) | Testing | Repairing | Repeat the focused check on release |"));
    assert!(rendered.contains("- [WS-653](issues/WS-653/README.md) · [WS-654](issues/WS-654/README.md)"));
    let summary = f.ok(COD, &["check-issues"]);
    assert_eq!(summary["open"], 2);
    assert_eq!(summary["closed"], 2);
    assert_eq!(summary["stages"]["Stage 1"], 2);
    assert_eq!(summary["stages"]["Stage 2"], 0);
    assert_eq!(summary["states"]["Repairing"], 1);
    assert_eq!(f.ok(COD, &["issues"])["open"], 2);
    let open = f.ok(COD, &["issues", ID]);
    assert!(open["revision"].is_string());
    assert!(open["row"].as_str().unwrap().lines().next().unwrap().contains("Repairing"));
    assert_eq!(open["document"]["repair"], detail("Repair", "Unknown."));
    assert!(!f.key(ID).is_empty());
    let closed = f.ok(COD, &["issues", "WS-653"]);
    assert_eq!(closed["open"], false);
    assert_eq!(closed["document"]["review"], detail("Review", "Unknown."));
    f.no(COD, &["checkout", "WS-653", "any", FILE], "No open issue");
    f.no(COD, &["send", "Off-tracker note", "WS-655"], "No open issue");
    f.no(COD, &["send", "Off-tracker note", ID], "for issue notes");
    f.no(COD, &["send", "Off-tracker note", "WS-653"], "for issue notes");
    f.ok(COD, &["send", "markdowns/issues/WS-653/README.md", "WS-653"]);
}

#[test]
fn accepts_exact_navigation_after_metadata_without_counting_it_as_section_content() {
    let f = issue_fixture();
    let path = "markdowns/issues/WS-651/README.md";
    let navigation = "[Repair](repair.md) · [Review](review.md) · [Verification](verification.md)";
    let original = page(ID, "An open issue", "Stage 1", "Repairing");
    let overview = original
        .replace("## Finding", &format!("{navigation}\n\n## Finding"))
        .replace("[Repair](repair.md) · [Review](review.md)\n\n## Verification", "\n## Verification")
        .replace("[Verification](verification.md)\n\n## History", "\n## History");
    f.put(path, &overview);
    f.ok(COD, &["check-issues"]);

    for invalid in ["Additional intake text.", "**Owner** Second owner"] {
        f.put(path, &overview.replace(navigation, &format!("{navigation}\n{invalid}")));
        f.no(COD, &["check-issues"], "unexpected text or duplicate metadata");
    }
    for links in [navigation, "[Repair](repair.md)"] {
        f.put(path, &overview.replace("Original symptom.", links));
        f.no(COD, &["check-issues"], "empty or unexpected issue section");
    }
}

#[test]
fn rejects_wrong_totals_and_index_identity() {
    let f = issue_fixture();
    let original = index(&f);
    for (before, after, reason) in [
        ("| Repairing | 1 |", "| Repairing | 2 |", "totals differ"),
        ("| Stage 1 | 2 |", "| Stage 2 | 2 |", "Duplicate open count"),
        ("(issues/WS-651/README.md)", "(issues/WS-653/README.md)", "matching relative issue link"),
        ("[WS-653](issues/WS-653/README.md)", "[WS-651](issues/WS-651/README.md)", "Duplicate issue ID"),
        ("| WS-651 |", "| WS-65x |", "malformed row"),
        ("## Closed", "## Archived", "Expected Open table and Closed"),
        ("Repeat the focused check on release", "Different check", "issue folder and index disagree"),
    ] {
        f.put("markdowns/issues.md", &original.replace(before, after));
        f.no(COD, &["check-issues"], reason);
    }
}

#[test]
fn requires_generated_index_without_authored_text_or_presentation_drift() {
    let f = issue_fixture();
    let original = index(&f);
    for (before, after) in [
        ("## Open\n", "An extra authored note.\n\n## Open\n"),
        ("## Open\n", "## Extra notes\n\nAn extra authored note.\n\n## Open\n"),
        ("| ID | Title |", "| ID | Subject |"),
    ] {
        f.put("markdowns/issues.md", &original.replace(before, after));
        f.no(COD, &["check-issues"], "Issue index differs from the generated presentation");
        f.no(COD, &["issues", ID], "Issue index differs from the generated presentation");
    }
    f.put("markdowns/issues.md", &original);
    f.ok(COD, &["check-issues"]);
}

#[test]
fn rejects_missing_conflicting_or_off_tracker_files() {
    let f = issue_fixture();
    let path = "markdowns/issues/WS-651/README.md";
    let original = page(ID, "An open issue", "Stage 1", "Repairing");
    f.put(path, &original.replace("**State** Repairing", "**State** Review"));
    f.no(COD, &["check-issues"], "issue folder and index disagree");
    f.no(COD, &["issues", ID], "issue folder and index disagree");
    f.put(path, &original.replace("**Owner** Testing\n", ""));
    f.no(COD, &["check-issues"], "missing Owner");
    f.put(path, &original.replace("**Next** Repeat the focused check on release\n", ""));
    f.no(COD, &["check-issues"], "missing Next");
    f.put(path, &original.replace("## Verification\nOriginal verification recorded.\n[Verification](verification.md)\n", ""));
    f.no(COD, &["check-issues"], "unexpected issue section");
    f.put(path, &original);
    f.put("markdowns/issues/WS-651/extra.md", "Off-tracker note");
    f.no(COD, &["check-issues"], "unexpected issue file");
    std::fs::remove_file(f.0.join("markdowns/issues/WS-651/extra.md")).unwrap();
    f.put("markdowns/issues/WS-651.md", &original);
    f.no(COD, &["generate-issue-index"], "Unexpected entry in issue directory");
    std::fs::remove_file(f.0.join("markdowns/issues/WS-651.md")).unwrap();
    f.put(REVIEW, "# Review\n\nMissing backlink.\n");
    f.no(COD, &["check-issues"], "review.md: expected heading, overview backlink and details");
    f.put(REVIEW, &detail("Review", "Unknown."));
    std::fs::remove_file(f.0.join(VERIFICATION)).unwrap();
    f.no(COD, &["check-issues"], "verification.md");
}

#[test]
fn legacy_register_is_available_only_to_synthetic_fixtures() {
    let f = Fixture::new();
    let legacy = f.ok(COD, &["issues", ID]);
    assert!(legacy["revision"].is_string());
    assert!(legacy.get("document").is_none());

    for marker in [".git/config", "Cargo.toml", "tools/workflow/main/Cargo.toml"] {
        let checkout = Fixture::new();
        checkout.put(marker, "");
        checkout.no(COD, &["issues", ID], "Open: expected ID, title, Owner, State");
    }
}

#[test]
fn an_empty_canonical_folder_still_requires_a_current_index() {
    let f = Fixture::new();
    std::fs::create_dir(f.0.join("markdowns/issues")).unwrap();
    f.no(COD, &["issues", ID], "Open: expected ID, title, Owner, State");

    f.put("markdowns/issues.md", &index(&f));
    assert_eq!(f.ok(COD, &["issues"])["open"], 0);
    let summary = f.ok(COD, &["check-issues"]);
    assert_eq!(summary["open"], 0);
    assert_eq!(summary["closed"], 0);
}

#[test]
fn reads_archive_metadata_and_refuses_inconsistent_lifecycle_dates() {
    let f = issue_fixture();
    let closed_path = "markdowns/issues/WS-653/README.md";
    let open_path = "markdowns/issues/WS-651/README.md";
    let closed = page("WS-653", "A closed issue", "Stage 2", "Closed");
    let open = page(ID, "An open issue", "Stage 1", "Repairing");
    let closed_date = "**Closed UTC** 2024-03-01";
    let archive_date = "**Archive UTC** 2024-03-01";
    let unknown = closed.replace(closed_date, "**Closed UTC** Unknown");
    f.put(closed_path, &unknown);
    let document = &f.ok(COD, &["issues", "WS-653"])["document"];
    assert_eq!(document["overview"], unknown);
    assert_eq!(document["closed_utc"], "Unknown");
    assert_eq!(document["archive_utc"], "2024-03-01");

    for (from, to, reason) in [
        (closed_date, "**Closed UTC** 2024-02-29", "Archive UTC must equal"),
        (closed_date, "", "missing Closed UTC"),
        (archive_date, "", "missing Archive UTC"),
        (archive_date, "**Archive UTC** 2024-02-30", "2024-02-30"),
        (archive_date, "**Archive UTC** 2107-12-31", "is in the future"),
    ] {
        f.put(closed_path, &closed.replace(from, to));
        f.no(COD, &["check-issues"], reason);
    }
    f.put(closed_path, &closed.replace(archive_date, &format!("{archive_date}\n**Earlier archives** 2024-03-01")));
    f.no(COD, &["check-issues"], "Conflicting or duplicate Earlier archives");
    f.put(closed_path, &closed);

    let finding = "## Finding";
    let reopened = open.replace(finding, &format!("**Earlier archives** 2024-02-29, 2024-03-01\n\n{finding}"));
    f.put(open_path, &reopened);
    let document = &f.ok(COD, &["issues", ID])["document"];
    assert_eq!(document["overview"], reopened);
    assert!(document["archive_utc"].is_null());
    assert_eq!(document["earlier_archives"], serde_json::json!(["2024-02-29", "2024-03-01"]));
    f.put(open_path, &reopened.replace("2024-02-29, 2024-03-01", "2024-02-29, 2024-02-29"));
    f.no(COD, &["check-issues"], "Conflicting or duplicate Earlier archives");
    f.put(open_path, &open.replace(finding, &format!("{archive_date}\n\n{finding}")));
    f.no(COD, &["check-issues"], "unexpected text or duplicate metadata");
}

#[test]
fn index_accepts_only_a_real_archive_directory_and_matching_archive_links() {
    let f = issue_fixture();
    let archive_dir = f.0.join("markdowns/issues/archive");
    f.put("markdowns/issues/archive", "");
    f.no(COD, &["generate-issue-index"], "Expected an ordinary directory");
    std::fs::remove_file(&archive_dir).unwrap();
    std::fs::create_dir(&archive_dir).unwrap();
    let rendered = index(&f);
    assert!(!rendered.contains("## Daily archives"));
    f.put("markdowns/issues.md", &format!("{rendered}\n## Daily archives\n\n- [2024-03-01](issues/archive/2024-03-01.zip)\n"));
    f.no(COD, &["check-issues"], "Daily archives section differs");
}

#[test]
fn requires_one_total_matching_unique_open_ids() {
    let f = issue_fixture();
    let original = index(&f);
    let row = "| **Total open** | **2** |";
    for (replacement, reason) in [
        ("| **Total open** | **3** |", "Total open is 3, but the index has 2 unique open IDs"),
        ("", "Missing Total open row"),
        ("| **Total open** | **2** |\n| **Total open** | **2** |", "Duplicate Total open row"),
        ("| **Total open** | **oops** |", "Invalid Total open count"),
    ] {
        f.put("markdowns/issues.md", &original.replace(row, replacement));
        f.no(COD, &["check-issues"], reason);
        f.no(COD, &["issues", ID], reason);
    }
}

#[test]
fn claims_and_planning_bind_each_support_file_without_cross_issue_drift() {
    let f = issue_fixture();
    let overview_path = "markdowns/issues/WS-651/README.md";
    f.no(COD, &["request", "Authorized local example"], "for issue notes");
    let request = f.ok(COD, &["request", overview_path]);
    let request_id = request["posted"].as_str().unwrap();
    f.ok(CLA, &["reply", request_id, "released", "release:CHECK-1", VERIFICATION, overview_path]);
    let status = f.ok(COD, &["status"]);
    f.ok(COD, &["accept", request_id, status["reply_key"].as_str().unwrap(), &f.queue()]);
    let original_index = index(&f);
    let initial = f.key(ID);
    let other_initial = f.key("WS-652");
    f.put(OTHER_REVIEW, &detail("Review", "Independent review observed."));
    assert_ne!(f.key("WS-652"), other_initial);
    assert_eq!(f.key(ID), initial);
    assert_eq!(index(&f), original_index);

    for (path, heading) in [(REPAIR, "Repair"), (REVIEW, "Review"), (VERIFICATION, "Verification")] {
        f.put(path, &detail(heading, "Unknown.").replace('\n', "\r\n"));
        assert_ne!(f.key(ID), initial);
        f.no(CLA, &["checkout", ID, &initial, FILE], "Stale issue or queue");
        f.put(path, &detail(heading, "Unknown."));
        assert_eq!(f.key(ID), initial);
    }
    let overview = page(ID, "An open issue", "Stage 1", "Repairing");
    f.put(overview_path, &overview.replace("Original symptom.", "Updated reproduction."));
    f.no(CLA, &["checkout", ID, &initial, FILE], "Stale issue or queue");
    f.put(overview_path, &overview);

    let token = f.ok(CLA, &["checkout", ID, &initial, FILE])["claim"]["token"]
        .as_str().unwrap().to_owned();
    f.put(FILE, "after");
    f.ok(CLA, &["ready", ID, &token, CASE, REPAIR]);
    f.put(OTHER_REVIEW, &detail("Review", "An unrelated updated review."));
    assert_eq!(f.ok(COD, &["plan"])["by_selector"][CASE][0], ID);
    let grant = f.grant_line(&token, "CHECK-1");
    f.put(".data/team/Queue.md",
        &format!("# Queue\n## MAIN releases\n{grant}\n<!-- end MAIN releases -->\n{QUEUE}"));

    f.put(REVIEW, &detail("Review", "This issue's review changed."));
    assert_eq!(index(&f), original_index);
    let plan = f.ok(COD, &["plan"]);
    assert_eq!(plan["ready"][0]["review"], "issue changed");
    assert!(plan["by_selector"][CASE].is_null());
    f.no(COD, &["link", ID, &token, "CHECK-1"], "Review the changed issue");
    f.no(COD, &["take", ID, &token, &f.queue(), "CHECK-1"], "Issue changed");
    f.no(CLA, &["ready", ID, &token, CASE, REPAIR], "Issue changed");

    let refreshed = f.key(ID);
    f.ok(CLA, &["refresh", ID, &token, &refreshed]);
    f.ok(CLA, &["ready", ID, &token, CASE, REPAIR]);
    assert_eq!(f.ok(COD, &["plan"])["by_selector"][CASE][0], ID);
    f.no(COD, &["take", ID, &token, &f.queue(), "CHECK-1"], "exact named RELEASE");
    f.ok(CLA, &["release", ID, &token, REVIEW]);
    assert!(f.ok(COD, &["issues", ID])["claim"].is_null());
}
