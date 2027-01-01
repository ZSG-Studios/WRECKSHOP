mod support;

use std::fs;
use support::{COD, Fixture, ID};

const OTHER: &str = "WS-652";
const ORIGINAL: &str = "Initial review of the isolated fixture.\n";
const UPDATE: &str = "\n## 2027-01-01 — Independent review\n\nThe focused check matched the repaired input and retained the refusal.\n";

fn phase_path(id: &str, phase: &str) -> String {
    format!("markdowns/issues/{id}/{phase}.md")
}

fn canonical_issue(fixture: &Fixture, id: &str) {
    fixture.put(
        &phase_path(id, "README"),
        &format!(
            "# {id} — Issue update fixture\n\n[Issue register](../../issues.md)\n\n\
             **Stage** Stage 1\n**State** Review\n**Owner** Testing\n\
             **Next** Review the fixture change.\n\n\
             ## Finding\nThe isolated fixture exercises a public issue update.\n\n\
             ## Repair and review\nReview the selected document.\n\n\
             ## Verification\nRecord the focused proof after release.\n\n\
             ## History\nThe synthetic issue was recorded.\n\n\
             [Repair](repair.md) · [Review](review.md) · [Verification](verification.md)\n"
        ),
    );
    for (phase, title) in [("repair", "Repair"), ("review", "Review"), ("verification", "Verification")] {
        fixture.put(
            &phase_path(id, phase),
            &format!("# {title}\n\n[Overview](README.md)\n\n{ORIGINAL}"),
        );
    }
}

fn refuses_finish(fixture: &Fixture, id: &str, phase: &str, baseline: &str, reason: &str) {
    let output = fixture.out(COD, &["issue-finish", id, phase, baseline]);
    assert_eq!(output.status.code(), Some(1), "{output:?}");
    assert!(output.stdout.is_empty(), "{output:?}");
    assert_eq!(String::from_utf8(output.stderr).unwrap().trim(), reason);
}

#[test]
fn issue_completion_requires_a_substantive_update_to_the_bound_public_phase() {
    let fixture = Fixture::new();
    for path in [".data/team/Queue.md", ".data/team/Sessions.md", "markdowns/issues.md"] {
        fs::remove_file(fixture.0.join(path)).unwrap();
    }
    fs::remove_dir(fixture.0.join(".data/team")).unwrap();
    fs::remove_dir(fixture.0.join(".data")).unwrap();
    canonical_issue(&fixture, ID);
    canonical_issue(&fixture, OTHER);

    let review = phase_path(ID, "review");
    let repair = phase_path(ID, "repair");
    let other_review = phase_path(OTHER, "review");
    let original = fs::read_to_string(fixture.0.join(&review)).unwrap();
    for phase in ["repair", "verification"] {
        let started = fixture.ok(COD, &["issue-start", ID, phase]);
        assert_eq!(started["path"], phase_path(ID, phase));
        assert!(started["baseline"].as_str().unwrap().starts_with(&format!("v1:{ID}:{phase}:")));
    }
    let start = fixture.ok(COD, &["issue-start", ID, "review"]);
    assert_eq!(start["path"], review);
    let baseline = start["baseline"].as_str().expect("issue-start baseline");
    let no_update = "Append a substantive record to the assigned issue phase file";
    let wrong_binding = "Issue baseline belongs to a different issue or phase";

    refuses_finish(&fixture, ID, "review", baseline, no_update);
    refuses_finish(&fixture, ID, "review", "invalid", "Malformed issue baseline");

    let repair_original = fs::read_to_string(fixture.0.join(&repair)).unwrap();
    fixture.put(&repair, &format!("{repair_original}{UPDATE}"));
    refuses_finish(&fixture, ID, "repair", baseline, wrong_binding);
    refuses_finish(
        &fixture, ID, "review", baseline, "Assigned file baseline or other issue records changed",
    );
    fixture.put(&repair, &repair_original);

    let other_original = fs::read_to_string(fixture.0.join(&other_review)).unwrap();
    fixture.put(&other_review, &format!("{other_original}{UPDATE}"));
    refuses_finish(&fixture, OTHER, "review", baseline, wrong_binding);
    refuses_finish(&fixture, ID, "review", baseline, no_update);
    fixture.put(&other_review, &other_original);

    fixture.put(&review, &format!("{original}\n \t\n"));
    refuses_finish(&fixture, ID, "review", baseline, no_update);

    let updated = format!("{original}{UPDATE}");
    fixture.put(&review, &updated);
    let finish = fixture.ok(COD, &["issue-finish", ID, "review", baseline]);
    assert_eq!(finish["path"], review);
    assert_eq!(finish.as_object().unwrap().len(), 2);
    let next = fixture.ok(COD, &["issue-start", ID, "review"]);
    let revision = next["baseline"].as_str().unwrap().rsplit_once(':').unwrap().1;
    assert_ne!(baseline.rsplit_once(':').unwrap().1, revision);
    assert_eq!(finish["revision"], revision);
    assert_eq!(fs::read_to_string(fixture.0.join(&review)).unwrap(), updated);
    assert!(!fixture.0.join(".data").exists());
    assert!(!fixture.0.join("markdowns/issues.md").exists());

    fixture.put(".data/team/Queue.md", support::QUEUE);
    fixture.put(
        ".data/team/Sessions.md",
        "## Codex threads\n| WRECKSHOP · MAIN | codex-example |\n",
    );
    fixture.no(COD, &["request", &review], "Missing current Claude MAIN in Sessions.md");
}
