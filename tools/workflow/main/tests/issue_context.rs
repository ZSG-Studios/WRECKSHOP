mod support;

use serde_json::{Value, json};
use std::{io::Write, process::Stdio};
use support::{CLA, COD, Fixture, ID};

const OTHER: &str = "WS-652";
const CLOSED: &str = "WS-653";
const REPAIR: &str = "markdowns/issues/WS-651/repair.md";

fn folder(f: &Fixture, id: &str, title: &str, closed: bool) {
    let state = if closed { "Closed" } else { "Repairing" };
    let status_detail = if closed {
        "**Closed UTC** 2025-01-01\n**Archive UTC** 2025-01-01\n"
    } else {
        "**Next** Check the fixture\n"
    };
    let verification = if closed {
        "The original fixture observation was verified before closure."
    } else {
        "The changed fixture still needs its matching check."
    };
    let path = format!("markdowns/issues/{id}");
    f.put(
        &format!("{path}/README.md"),
        &format!(
            "# {id} — {title}\n\n[Issue register](../../issues.md)\n\n\
             **Stage** Stage 1\n**State** {state}\n**Owner** Testing\n{status_detail}\n\
             ## Finding\nOriginal fixture symptom.\n\n\
             ## Repair and review\n[Repair](repair.md) and [Review](review.md).\n\n\
             ## Verification\n{verification} [Verification](verification.md).\n\n\
             ## History\n2025-01-01: Recorded the fixture finding and its verification scope.\n"
        ),
    );
    for (leaf, heading) in [("repair", "Repair"), ("review", "Review"), ("verification", "Verification")] {
        f.put(
            &format!("{path}/{leaf}.md"),
            &format!("# {heading}\n\n[Overview](README.md)\n\n{heading} fixture for {id}.\n"),
        );
    }
}

fn tracker() -> Fixture {
    let f = Fixture::new();
    folder(&f, ID, "One issue", false);
    folder(&f, OTHER, "Other issue", false);
    folder(&f, CLOSED, "Closed issue", true);
    let generated = f.out(COD, &["generate-issue-index"]);
    assert!(generated.status.success(), "{:?}", generated.stderr);
    f.put("markdowns/issues.md", &String::from_utf8(generated.stdout).unwrap());
    f
}

#[test]
fn exact_issue_returns_folder_and_matching_changes_only_change_its_revision() {
    let f = tracker();
    let open = f.ok(COD, &["issues", ID]);
    let context = open["context"].as_str().unwrap();
    assert!(context.contains("# WS-651 — One issue"));
    for section in ["Repair", "Review", "Verification"] {
        assert!(context.contains(&format!("{section} fixture for {ID}.")));
    }
    assert_eq!(f.ok(COD, &["issues", CLOSED])["open"], false);
    assert!(f.ok(COD, &["issues", CLOSED])["context"].as_str().unwrap().contains("Review fixture for WS-653."));
    let other = f.key(OTHER);
    f.put(REPAIR, "# Repair\n\n[Overview](README.md)\n\nNew matching fixture evidence.\n");
    let updated = f.ok(COD, &["issues", ID]);
    assert_ne!(open["revision"], updated["revision"]);
    assert!(updated["context"].as_str().unwrap().contains("New matching fixture evidence."));
    assert_eq!(f.key(OTHER), other);
}

#[test]
fn tracker_topics_require_exact_pointers_but_synthetic_messages_still_work() {
    let f = tracker();
    for args in [
        vec!["send", "A duplicate description", ID],
        vec!["send", "WS-651 has a duplicate description"],
        vec!["send", "A duplicate closed issue description", CLOSED],
        vec!["request", "WS-651 has a duplicate description"],
    ] {
        f.no(COD, &args, "for issue notes");
    }
    f.no(COD, &["send", REPAIR, OTHER], "different tracked issue");
    f.no(COD, &["send", ".data/team/../verification/result.json", ID], "for issue notes");
    f.no(COD, &["send", "markdowns/issues/WS-654/README.md"], "tracked issue");
    f.no(COD, &["send", "markdowns/issues/WS-653/extra.md"], "exact document path");
    let inferred_open = f.ok(COD, &["send", REPAIR]);
    let closed_path = "markdowns/issues/WS-653/verification.md";
    let inferred_closed = f.ok(COD, &["send", closed_path]);
    let open = f.ok(COD, &["history", ID]);
    let closed = f.ok(COD, &["history", CLOSED]);
    assert_eq!(open["messages"][0]["id"], inferred_open["posted"]);
    assert_eq!(open["messages"][0]["issue"], ID);
    assert_eq!(closed["messages"][0]["id"], inferred_closed["posted"]);
    assert_eq!(closed["messages"][0]["issue"], CLOSED);
    assert_eq!(f.ok(COD, &["history", OTHER])["messages"], json!([]));

    f.ok(COD, &["send", ".data/validation/verification/A123-B456/result.json", ID]);
    f.ok(COD, &["send", "release:FIXTURE-1", CLOSED]);
    let synthetic = Fixture::new();
    synthetic.ok(COD, &["send", "Synthetic example notes", ID]);
}

#[test]
fn mcp_uses_the_same_context_and_note_rules() {
    let f = tracker();
    let mut process = f.command(CLA, &["mcp"]).stdin(Stdio::piped()).stdout(Stdio::piped()).spawn().unwrap();
    let mut stdin = process.stdin.take().unwrap();
    for packet in [
        json!({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25"}}),
        json!({"jsonrpc":"2.0","method":"notifications/initialized"}),
        json!({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"wreckshop_main","arguments":{"action":"issues","args":[ID]}}}),
        json!({"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"wreckshop_main","arguments":{"action":"send","args":["Duplicate notes",ID]}}}),
        json!({"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"wreckshop_main","arguments":{"action":"send","args":[REPAIR]}}}),
    ] {
        writeln!(stdin, "{packet}").unwrap();
    }
    drop(stdin);
    let output = process.wait_with_output().unwrap();
    assert!(output.status.success());
    let packets: Vec<Value> = String::from_utf8(output.stdout).unwrap().lines()
        .map(|line| serde_json::from_str(line).unwrap()).collect();
    assert_eq!(packets[1]["result"]["isError"], false);
    assert!(packets[1]["result"]["content"][0]["text"].as_str().unwrap().contains("Verification fixture for WS-651."));
    assert_eq!(packets[2]["result"]["isError"], true);
    assert_eq!(packets[3]["result"]["isError"], false);
    let history = f.ok(COD, &["history", ID]);
    assert_eq!(history["messages"][0]["issue"], ID);
    assert_eq!(history["messages"][0]["text"], REPAIR);
}
