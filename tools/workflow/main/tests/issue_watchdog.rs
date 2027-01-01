mod support;

use serde_json::{Value, json};
use std::{
    collections::BTreeMap,
    fs,
    io::Write,
    path::{Path, PathBuf},
    process::{Output, Stdio},
    time::SystemTime,
};
use support::{COD, Fixture, ID};

fn canonical(closed: bool) -> Fixture {
    let fixture = Fixture::new();
    let base = format!("markdowns/issues/{ID}");
    let metadata = if closed {
        "**State** Closed\n**Owner** Client\n**Closed UTC** 2024-03-01\n**Archive UTC** 2024-03-01\n"
    } else {
        "**State** Review\n**Owner** Client\n**Next** Review the original receipt.\n"
    };
    fixture.put(
        &format!("{base}/README.md"),
        &format!(
            "# {ID} — Watchdog fixture\n\n[Issue register](../../issues.md)\n\n\
             **Stage** Stage 1\n{metadata}\n\
             ## Finding\nOriginal fixture observation.\n\n\
             ## Repair and review\nFixture repair and review.\n\n\
             ## Verification\nFixture receipt remains due.\n\n\
             ## History\nFixture intake.\n\n\
             [Repair](repair.md) · [Review](review.md) · [Verification](verification.md)\n"
        ),
    );
    for (leaf, heading) in [
        ("repair.md", "Repair"),
        ("review.md", "Review"),
        ("verification.md", "Verification"),
    ] {
        fixture.put(
            &format!("{base}/{leaf}"),
            &format!("# {heading}\n\n[Overview](README.md)\n\nFixture detail.\n"),
        );
    }
    regenerate_index(&fixture);
    fixture
}

fn regenerate_index(fixture: &Fixture) {
    let result = fixture.out(COD, &["generate-issue-index"]);
    assert!(result.status.success(), "{result:?}");
    fixture.put("markdowns/issues.md", &String::from_utf8(result.stdout).unwrap());
}

#[derive(Debug, PartialEq, Eq)]
struct Node {
    modified: SystemTime,
    bytes: Option<Vec<u8>>,
}

fn snapshot(root: &Path) -> BTreeMap<PathBuf, Node> {
    fn collect(root: &Path, dir: &Path, nodes: &mut BTreeMap<PathBuf, Node>) {
        for item in fs::read_dir(dir).unwrap() {
            let item = item.unwrap();
            let path = item.path();
            let metadata = fs::symlink_metadata(&path).unwrap();
            assert!(metadata.is_file() || metadata.is_dir(), "{path:?}");
            let bytes = metadata.is_file().then(|| fs::read(&path).unwrap());
            nodes.insert(
                path.strip_prefix(root).unwrap().to_owned(),
                Node { modified: metadata.modified().unwrap(), bytes },
            );
            if metadata.is_dir() {
                collect(root, &path, nodes);
            }
        }
    }

    let mut nodes = BTreeMap::new();
    collect(root, root, &mut nodes);
    nodes
}

fn watch(fixture: &Fixture, body: &[u8]) -> Output {
    let before = snapshot(&fixture.0);
    let mut child = fixture
        .command(COD, &["watch-issues"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    let sent = child.stdin.take().unwrap().write_all(body);
    let output = child.wait_with_output().unwrap();
    assert_eq!(snapshot(&fixture.0), before, "watch-issues modified the checkout");
    sent.unwrap();
    output
}

#[test]
fn watch_issues_refuses_malformed_stdin_without_writing_state() {
    let fixture = canonical(false);
    let result = watch(&fixture, b"{");
    assert_eq!(result.status.code(), Some(1));
    assert!(result.stdout.is_empty());
    let error = String::from_utf8_lossy(&result.stderr);
    let diagnostic = error.to_ascii_lowercase();
    assert!(
        diagnostic.contains("invalid watch-issues request"),
        "expected a JSON intake error from watch-issues: {error}"
    );
}

fn pointer(revision: &Value, owner: &str, assignment: &str, identity: &str) -> Value {
    json!({
        "issue": ID, "owner": owner, "assignment": assignment,
        "revision": revision, "identity": identity,
    })
}

fn entry(pointer: &Value) -> Value {
    json!({
        "pointer": pointer, "held": false, "active": false, "pending": null,
        "signals": {"missing_pickup": false, "missing_proof": false},
    })
}

fn event(identity: &str, kind: &str, data: Value) -> Value {
    json!({"identity": identity, "change": {"kind": kind, "data": data}})
}

fn advise(fixture: &Fixture, entry: &Value, current: &Value, changes: &[Value]) -> Value {
    let request = json!({"schema": 1, "entry": entry, "current": current, "changes": changes});
    let output = watch(fixture, &serde_json::to_vec(&request).unwrap());
    assert!(output.status.success(), "{output:?}");
    serde_json::from_slice(&output.stdout).unwrap()
}

fn current_pointer(fixture: &Fixture) -> Value {
    // Obtain the real canonical revision from the one-issue response. A valid
    // but stale query is advisory and must not advance the working entry.
    let stale = pointer(&json!("0".repeat(64)), "Client", "repair-one", "original");
    let result = advise(fixture, &entry(&stale), &stale, &[]);
    assert_eq!(result["schema"], 1);
    assert_eq!(result["delta"], json!({"action": "conflict"}));
    let revision = result["revision"].as_str().unwrap();
    assert_eq!(revision.len(), 64);
    assert_ne!(revision, stale["revision"].as_str().unwrap());
    pointer(&result["revision"], "Client", "repair-one", "original")
}

#[test]
fn watch_issues_refreshes_changed_canonical_input_then_repeats_as_unchanged() {
    let fixture = canonical(false);
    let previous = current_pointer(&fixture);
    let existing = entry(&previous);
    let initial = advise(&fixture, &existing, &previous, &[]);
    assert_eq!(initial["delta"], json!({"action": "unchanged"}));
    assert_eq!(initial["sync_index"], false);

    fixture.put(
        &format!("markdowns/issues/{ID}/review.md"),
        "# Review\n\n[Overview](README.md)\n\nRevised fixture evidence.\n",
    );
    let current = current_pointer(&fixture);
    assert_ne!(current["revision"], previous["revision"]);
    let changed = event("revision", "refresh", json!({"source": previous, "current": current}));
    let refreshed = advise(&fixture, &existing, &current, &[changed.clone()]);
    assert_eq!(refreshed["delta"], json!({"action": "sync", "data": entry(&current)}));
    let repeated = advise(&fixture, &refreshed["delta"]["data"], &current, &[changed]);
    assert_eq!(repeated["delta"], json!({"action": "unchanged"}));
}

#[test]
fn watch_issues_uses_only_its_folder_and_flags_missing_or_stale_index() {
    let fixture = canonical(false);
    let original = fs::read_to_string(fixture.0.join("markdowns/issues.md")).unwrap();
    let current = current_pointer(&fixture);
    // A whole-tree validator would reject this unrelated incomplete issue.
    fixture.put("markdowns/issues/WS-652/README.md", "Unrelated incomplete fixture.\n");
    let read = advise(&fixture, &entry(&current), &current, &[]);
    assert_eq!(read["sync_index"], false);
    assert_eq!(read["delta"], json!({"action": "unchanged"}));

    fs::remove_file(fixture.0.join("markdowns/issues.md")).unwrap();
    let missing = advise(&fixture, &entry(&current), &current, &[]);
    assert_eq!(missing["sync_index"], true);
    assert_eq!(missing["revision"], current["revision"]);
    assert_eq!(missing["delta"], json!({"action": "unchanged"}));

    fixture.put("markdowns/issues.md", &original.replace("| Client |", "| Other |"));
    let stale = advise(&fixture, &entry(&current), &current, &[]);
    assert_eq!(stale["sync_index"], true);
    assert_eq!(stale["delta"], json!({"action": "unchanged"}));
}

#[test]
fn watch_issues_requires_verified_closure_archive_and_resolved_proof() {
    let fixture = canonical(true);
    let current = current_pointer(&fixture);
    let existing = entry(&current);
    let closure = event("closure", "verified_closed", json!({
        "current": current, "receipt": "warden-verified"
    }));
    let unarchived = advise(&fixture, &existing, &current, &[closure.clone()]);
    assert_eq!(unarchived["closed"], true);
    assert_eq!(unarchived["sync_archive"], true);
    assert_eq!(unarchived["delta"], json!({"action": "unchanged"}));

    // Publish only the synthetic fixture archive, before snapshotting each
    // advisory invocation. The command under test must not create it.
    fixture.ok(COD, &["archive-issues"]);
    assert!(fixture.0.join("markdowns/issues/archive/2024-03-01.zip").is_file());
    let missing_link = advise(&fixture, &existing, &current, &[closure.clone()]);
    assert_eq!(missing_link["sync_archive"], false);
    assert_eq!(missing_link["sync_index"], true);
    assert_eq!(missing_link["delta"], json!({"action": "unchanged"}));

    let without_daily = fs::read_to_string(fixture.0.join("markdowns/issues.md")).unwrap();
    fixture.put(
        "markdowns/issues.md",
        &format!(
            "{without_daily}\n## Daily archives\n\n\
             - [2024-03-01 UTC](issues/archive/2024-03-02.zip)\n"
        ),
    );
    let wrong_link = advise(&fixture, &existing, &current, &[closure.clone()]);
    assert_eq!(wrong_link["sync_archive"], false);
    assert_eq!(wrong_link["sync_index"], true);
    assert_eq!(wrong_link["delta"], json!({"action": "unchanged"}));

    regenerate_index(&fixture);
    let without_receipt = advise(&fixture, &existing, &current, &[]);
    assert_eq!(without_receipt["sync_index"], false);
    assert_eq!(without_receipt["sync_archive"], false);
    assert_eq!(without_receipt["delta"], json!({"action": "unchanged"}));

    let mut missing = existing.clone();
    missing["signals"]["missing_proof"] = json!(true);
    let blocked = advise(&fixture, &missing, &current, &[closure.clone()]);
    assert_eq!(blocked["delta"], json!({"action": "unchanged"}));
    let proof = event("proof", "proof_received", json!({"current": current, "receipt": "proof"}));
    let closed = advise(&fixture, &missing, &current, &[closure, proof]);
    assert_eq!(closed["delta"], json!({
        "action": "closed", "data": {"unload": current, "receipt": "warden-verified"}
    }));
}

#[test]
fn watch_issues_retires_transfer_source_only_after_matching_pickup() {
    let fixture = canonical(false);
    let source = current_pointer(&fixture);
    let existing = entry(&source);
    let destination = pointer(&source["revision"], "Server", "repair-two", "assigned");
    let transfer = json!({
        "source": source, "destination": destination, "authorization": "main-transfer",
    });
    let authorization = event("authorization", "authorized", transfer.clone());
    let pickup = event("pickup", "pickup", json!({
        "transfer": transfer, "observed": destination, "receipt": "actual-pickup",
    }));
    // The source stays current while the authorization awaits pickup.
    assert_eq!(source["revision"], destination["revision"]);
    let pending = advise(&fixture, &existing, &source, &[authorization.clone()]);
    let mut expected_pending = existing.clone();
    expected_pending["pending"] = transfer.clone();
    assert_eq!(pending["delta"], json!({"action": "sync", "data": expected_pending}));
    let pending_entry = pending["delta"]["data"].clone();
    assert_eq!(pending_entry["pointer"], source);

    let repeat = advise(&fixture, &pending_entry, &source, &[]);
    assert_eq!(repeat["delta"], json!({"action": "unchanged"}));
    let early_pickup = advise(&fixture, &pending_entry, &source, &[pickup.clone()]);
    assert_eq!(early_pickup["delta"], json!({"action": "unchanged"}));

    let mut wrong = pickup.clone();
    wrong["change"]["data"]["observed"]["identity"] = json!("different-pickup");
    assert_eq!(
        advise(&fixture, &pending_entry, &destination, &[wrong])["delta"],
        json!({"action": "unchanged"})
    );

    let stale_destination = pointer(&json!("0".repeat(64)), "Server", "repair-old", "stale");
    let stale_transfer = json!({
        "source": source, "destination": stale_destination, "authorization": "old-transfer",
    });
    assert_eq!(
        advise(&fixture, &existing, &destination, &[event("stale", "authorized", stale_transfer)])["delta"],
        json!({"action": "unchanged"})
    );

    let competitor = pointer(&source["revision"], "Workflow", "repair-three", "competing");
    let competing = event("competing", "authorized", json!({
        "source": source, "destination": competitor, "authorization": "second-transfer",
    }));
    assert_eq!(
        advise(&fixture, &existing, &destination, &[authorization, competing, pickup.clone()])["delta"],
        json!({"action": "conflict"})
    );

    for flag in ["held", "active"] {
        let mut blocked = pending_entry.clone();
        blocked[flag] = json!(true);
        assert_eq!(
            advise(&fixture, &blocked, &destination, &[pickup.clone()])["delta"],
            json!({"action": "unchanged"})
        );
    }
    let moved = advise(&fixture, &pending_entry, &destination, &[pickup]);
    assert_eq!(moved["delta"], json!({
        "action": "transfer",
        "data": {"unload": source, "destination": entry(&destination), "receipt": "actual-pickup"},
    }));
}

#[test]
fn watch_issues_refreshes_and_closes_the_original_entry_in_one_batch() {
    let fixture = canonical(false);
    let previous = current_pointer(&fixture);
    let existing = entry(&previous);
    close_fixture(&fixture);
    fixture.ok(COD, &["archive-issues"]);
    regenerate_index(&fixture);
    let current = current_pointer(&fixture);
    assert_ne!(current["revision"], previous["revision"]);
    let refresh = event("revision", "refresh", json!({"source": previous, "current": current}));
    let closure = event("closure", "verified_closed", json!({
        "current": current, "receipt": "warden-verified",
    }));

    let closure_alone = advise(&fixture, &existing, &current, &[closure.clone()]);
    assert_eq!(closure_alone["delta"], json!({"action": "unchanged"}));
    let result = advise(&fixture, &existing, &current, &[refresh, closure]);
    assert_eq!(result["sync_index"], false);
    assert_eq!(result["sync_archive"], false);
    assert_eq!(result["delta"], json!({
        "action": "closed", "data": {"unload": previous, "receipt": "warden-verified"},
    }));
}

fn close_fixture(fixture: &Fixture) {
    let page = format!("markdowns/issues/{ID}/README.md");
    let before = fs::read_to_string(fixture.0.join(&page)).unwrap();
    let closed = before
        .replace("**State** Review\n", "**State** Closed\n")
        .replace(
            "**Next** Review the original receipt.\n",
            "**Closed UTC** 2024-03-01\n**Archive UTC** 2024-03-01\n",
        );
    assert_ne!(closed, before);
    fixture.put(&page, &closed);
}

#[test]
fn watch_issues_preserves_refresh_until_stale_closure_records_match() {
    let fixture = canonical(false);
    let previous = current_pointer(&fixture);
    close_fixture(&fixture);
    fixture.ok(COD, &["archive-issues"]);

    // Keep the previous open index and the real closed ZIP. A subsequent
    // canonical review edit makes the ZIP stale as well as the index.
    let archive = fixture.0.join("markdowns/issues/archive/2024-03-01.zip");
    let stale_zip = fs::read(&archive).unwrap();
    fixture.put(
        &format!("markdowns/issues/{ID}/review.md"),
        "# Review\n\n[Overview](README.md)\n\nFinal verified closure evidence.\n",
    );
    let current = current_pointer(&fixture);
    assert_ne!(previous["revision"], current["revision"]);
    let refresh = event("revision", "refresh", json!({"source": previous, "current": current}));
    let closure = event("closure", "verified_closed", json!({
        "current": current, "receipt": "warden-verified",
    }));
    let deferred = advise(
        &fixture,
        &entry(&previous),
        &current,
        &[refresh, closure.clone()],
    );
    assert_eq!(deferred["sync_index"], true);
    assert_eq!(deferred["sync_archive"], true);
    assert_eq!(deferred["delta"], json!({"action": "sync", "data": entry(&current)}));
    assert_eq!(fs::read(&archive).unwrap(), stale_zip);

    // Replace only this synthetic archive, outside the Watchdog invocation.
    fs::remove_file(&archive).unwrap();
    fixture.ok(COD, &["archive-issues"]);
    assert_ne!(fs::read(&archive).unwrap(), stale_zip);
    regenerate_index(&fixture);
    let closed = advise(&fixture, &deferred["delta"]["data"], &current, &[closure]);
    assert_eq!(closed["sync_index"], false);
    assert_eq!(closed["sync_archive"], false);
    assert_eq!(closed["delta"], json!({
        "action": "closed", "data": {"unload": current, "receipt": "warden-verified"},
    }));
}
