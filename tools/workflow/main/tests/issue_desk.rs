mod support;
use support::{CASE, CLA, COD, FILE, Fixture, ID};

fn canonical(open: bool) -> Fixture {
    let fixture = Fixture::new();
    let closed_dates = "**Closed UTC** 2026-12-31\n**Archive UTC** 2026-12-31\n";
    for (id, state, state_fields, recorded) in [
        if open {
            (ID, "Repairing", "**Next** Review the focused receipt\n", "2027-01-01")
        } else {
            (ID, "Closed", closed_dates, "2026-12-31")
        },
        ("WS-653", "Closed", closed_dates, "2026-12-31"),
    ] {
        let base = format!("markdowns/issues/{id}");
        fixture.put(
            &format!("{base}/README.md"),
            &format!(
                "# {id} — Fixture issue\n\n[Issue register](../../issues.md)\n\n\
                 **Stage** Stage 1\n**State** {state}\n**Owner** Testing\n{state_fields}\n\
                 ## Finding\nOriginal observation.\n\n\
                 ## Repair and review\nThe fixture has a repair and an independent review.\n\n\
                 [Repair](repair.md) · [Review](review.md)\n\n\
                 ## Verification\nThe fixture records the evidence for this state.\n\n\
                 [Verification](verification.md)\n\n\
                 ## History\n- {recorded}: Fixture state recorded.\n"
            ),
        );
        for (file, heading) in [
            ("repair.md", "Repair"),
            ("review.md", "Review"),
            ("verification.md", "Verification"),
        ] {
            fixture.put(
                &format!("{base}/{file}"),
                &format!("# {heading}\n\n[Overview](README.md)\n\nFixture evidence.\n"),
            );
        }
    }
    let generated = fixture.out(COD, &["generate-issue-index"]);
    assert!(generated.status.success(), "{:?}", generated.stderr);
    fixture.put("markdowns/issues.md", &String::from_utf8(generated.stdout).unwrap());
    fixture
}

#[test]
fn canonical_checkout_and_messages_store_only_issue_references() {
    let f = canonical(true);
    let open = "markdowns/issues/WS-651/README.md";
    let closed = "markdowns/issues/WS-653/verification.md";
    f.no(COD, &["send", "Free-form issue finding", ID], "issue notes");
    f.no(COD, &["send", "Free-form issue finding"], "issue notes");
    f.no(COD, &["send", "WS-653 old narrative"], "issue notes");
    f.no(COD, &["send", closed, ID], "different tracked issue");
    f.no(COD, &["send", ".data/tmp/../team/result.json", ID], "issue notes");
    f.no(
        COD,
        &["send", "markdowns/issues/WS-999/README.md"],
        "tracked issue",
    );
    f.no(COD, &["request", "WS-653 old narrative"], "issue notes");
    assert_eq!(f.ok(COD, &["history"])["messages"], serde_json::json!([]));

    f.ok(COD, &["checkout", ID, &f.key(ID), FILE]);
    f.ok(COD, &["send", closed, "WS-653"]);
    f.ok(COD, &["send", ".data/tmp/proof/result.json", ID]);
    let history = f.ok(COD, &["history"]);
    let rows = history["messages"].as_array().unwrap();
    assert_eq!(rows.len(), 3);
    assert_eq!(rows[0]["text"], open);
    assert_eq!(rows[1]["text"], closed);
    assert_eq!(rows[2]["text"], ".data/tmp/proof/result.json");
}

#[test]
fn canonical_ready_uses_a_reference_and_binds_issue_revision() {
    let f = canonical(true);
    let claim = f.ok(COD, &["checkout", ID, &f.key(ID), FILE]);
    let token = claim["claim"]["token"].as_str().unwrap();
    let repair = "markdowns/issues/WS-651/repair.md";
    f.put(FILE, "reviewed fixture change");
    let result = f.ok(COD, &["ready", ID, token, CASE, repair]);
    let fix = &result["claim"]["fix"];
    assert_eq!(fix["summary"], repair);
    assert!(fix["issue_revision"].as_str().is_some_and(|revision| !revision.is_empty()));
    let history = f.ok(COD, &["history", ID]);
    assert_eq!(history["messages"][1]["text"], repair);
}

#[test]
fn historical_messages_remain_readable_after_canonical_restrictions() {
    let f = canonical(false);
    f.put(
        ".data/team/Main/state.json",
        &serde_json::json!({
            "version": 1, "pair": {"codex":"codex-example","claude":"claude-example"},
            "serial": 1, "accepted": null, "claims": {},
            "messages": [{"id":1,"at":1,"from":"codex","to":"claude",
                "issue":"WS-653","text":"Original historical record","read":null}]
        })
        .to_string(),
    );
    assert_eq!(
        f.ok(CLA, &["inbox"])["messages"][0]["text"],
        "Original historical record"
    );
    f.no(COD, &["send", "Free-form issue finding"], "issue notes");
    f.ok(CLA, &["ack", "1"]);
    let history = f.ok(CLA, &["history", "WS-653"]);
    assert_eq!(history["messages"][0]["text"], "Original historical record");
    assert!(history["messages"][0]["read"].is_number());
}

#[test]
fn legacy_fixture_keeps_its_existing_message_behavior() {
    let f = Fixture::new();
    f.ok(COD, &["send", "Legacy fixture note", ID]);
    assert_eq!(
        f.ok(CLA, &["inbox"])["messages"][0]["text"],
        "Legacy fixture note"
    );
    let claim = f.ok(COD, &["checkout", ID, &f.key(ID), FILE]);
    let token = claim["claim"]["token"].as_str().unwrap();
    f.put(FILE, "legacy fixture change");
    let result = f.ok(COD, &["ready", ID, token, CASE, "Legacy repair note"]);
    assert!(result["claim"]["fix"].get("issue_revision").is_none());
}

#[test]
fn canonical_handoff_keeps_only_operational_fields() {
    let f = canonical(true);
    let open = "markdowns/issues/WS-651/README.md";
    let verification = "markdowns/issues/WS-651/verification.md";
    f.no(COD, &["send", "authority:accepted"], "operational reference");
    let request = f.ok(COD, &["request", open]);
    let id = request["posted"].as_str().unwrap();
    f.no(
        CLA,
        &["reply", id, "released", "free-form batch", verification, open],
        "issue notes",
    );
    f.ok(CLA, &["reply", id, "released", "release:CHECK-1", verification, open]);
    let status = f.ok(COD, &["status"]);
    f.ok(COD, &[
        "accept", id, status["reply_key"].as_str().unwrap(), status["queue"].as_str().unwrap(),
    ]);
    assert_eq!(f.ok(CLA, &["inbox"])["messages"][0]["text"], "authority:accepted");
}
