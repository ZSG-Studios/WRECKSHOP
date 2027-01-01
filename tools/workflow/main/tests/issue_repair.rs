mod support;

use support::{CASE, CLA, COD, FILE, Fixture, ID, QUEUE, RES};

const OVERVIEW: &str = "markdowns/issues/WS-651/README.md";
const REPAIR: &str = "markdowns/issues/WS-651/repair.md";
const REVIEW: &str = "markdowns/issues/WS-651/review.md";
const VERIFY: &str = "markdowns/issues/WS-651/verification.md";
const RECEIPT: &str = "01234567-89ab-cdef-0123-456789abcdef";

fn tracked_fixture() -> Fixture {
    let f = Fixture::new();
    f.put("Cargo.toml", "[workspace]\n");
    f.put("markdowns/issues/WS-651/README.md", "# WS-651 — An open issue\n\
        \n[Issue register](../../issues.md)\n\
        \n**Stage** Stage 1\n**State** Repairing\n**Owner** Testing\n**Next** Verify fixture\n\
        \n## Finding\nTest finding.\n\
        \n## Repair and review\nThe fixture records its repair and review in separate pages.\n\
        [Repair](repair.md) · [Review](review.md)\n\
        \n## Verification\nThe focused fixture check remains due.\n\
        [Verification](verification.md)\n\
        \n## History\nUnknown.\n");
    for (path, title) in [(REPAIR, "Repair"), (REVIEW, "Review"), (VERIFY, "Verification")] {
        f.put(path, &format!("# {title}\n\n[Overview](README.md)\n\nUnknown.\n"));
    }
    let generated = f.out(COD, &["generate-issue-index"]);
    assert!(generated.status.success(), "{:?}", generated.stderr);
    f.put("markdowns/issues.md", &String::from_utf8(generated.stdout).unwrap());
    f
}

fn checkout(f: &Fixture) -> String {
    let request = f.ok(COD, &["request", OVERVIEW]);
    let id = request["posted"].as_str().unwrap();
    f.ok(CLA, &["reply", id, "released", "release:CHECK-1", VERIFY, OVERVIEW]);
    let status = f.ok(COD, &["status"]);
    f.ok(COD, &["accept", id, status["reply_key"].as_str().unwrap(), &f.queue()]);
    let reply = f.ok(CLA, &["checkout", ID, &f.key(ID), FILE]);
    f.put(FILE, "after");
    reply["claim"]["token"].as_str().unwrap().to_owned()
}

fn last_message(f: &Fixture) -> String {
    let history = f.ok(COD, &["history", ID]);
    history["messages"].as_array().unwrap().last().unwrap()["text"]
        .as_str().unwrap().to_owned()
}

#[test]
fn tracked_repairs_use_existing_phase_specific_pointers_and_receipt_ids() {
    let f = tracked_fixture();
    let token = checkout(&f);
    for wrong in ["free prose", "markdowns/issues/WS-652/repair.md", REVIEW,
                  "markdowns/issues/WS-651/./repair.md"] {
        f.no(CLA, &["ready", ID, &token, CASE, wrong], "canonical issue pointer");
    }
    f.no(CLA, &["ready", ID, &token, CASE, REPAIR, "rebuild this"], "receipt UUID");
    let ready = f.ok(CLA, &["ready", ID, &token, CASE, REPAIR, RECEIPT]);
    assert_eq!(ready["claim"]["fix"]["summary"], REPAIR);
    assert_eq!(ready["claim"]["fix"]["build"], RECEIPT);
    assert!(ready["claim"]["fix"]["issue_revision"].is_string());
    assert_eq!(last_message(&f), REPAIR);
    f.take(&token);
    assert_eq!(last_message(&f), REPAIR);
    f.no(COD, &["fail", ID, &token, "CHECK-1", "raw failure"], "canonical issue pointer");
    f.no(COD, &["fail", ID, &token, "CHECK-1", VERIFY, "raw evidence"], "receipt UUID");
    f.ok(COD, &["fail", ID, &token, "CHECK-1", VERIFY, RECEIPT]);
    assert_eq!(last_message(&f), format!(".data/validation/verification/{RECEIPT}/result.json"));
    f.no(CLA, &["release", ID, &token, "review prose"], "canonical issue pointer");
    f.ok(CLA, &["release", ID, &token, REVIEW]);
    assert_eq!(last_message(&f), REVIEW);
}

#[test]
fn untracked_project_rows_do_not_enable_legacy_fixture_messages() {
    let f = Fixture::new();
    f.put("Cargo.toml", "[workspace]\n");
    assert!(!f.out(COD, &["status"]).status.success());
}

#[test]
fn changed_folder_displaces_unused_grant_without_changing_source_or_checkout() {
    let f = tracked_fixture();
    let token = checkout(&f);
    let first = f.ok(CLA, &["ready", ID, &token, CASE, REPAIR]);
    let before = f.grant_line(&token, "CHECK-1");
    let unchanged = f.ok(CLA, &["refresh", ID, &token, &f.key(ID)]);
    assert_eq!(unchanged["claim"]["fix"], first["claim"]["fix"]);
    assert_eq!(f.grant_line(&token, "CHECK-1"), before);
    assert_eq!(last_message(&f), OVERVIEW);

    f.put(".data/team/Queue.md", &format!("# Queue\n## MAIN releases\n{before}\n<!-- end MAIN releases -->\n{QUEUE}"));
    f.put(REVIEW, "# Review\n\n[Overview](README.md)\n\nChanged review.\n");
    f.no(COD, &["take", ID, &token, &f.queue(), "CHECK-1"], "Issue changed");
    let refreshed = f.ok(CLA, &["refresh", ID, &token, &f.key(ID)]);
    assert_eq!(refreshed["claim"]["token"], token.as_str());
    assert!(refreshed["claim"]["fix"].is_null());
    f.no(COD, &["take", ID, &token, &f.queue(), "CHECK-1"], "mark the fix ready");
    let new = f.ok(CLA, &["ready", ID, &token, CASE, REPAIR]);
    assert_eq!(new["claim"]["fix"]["files"], first["claim"]["fix"]["files"]);
    assert_ne!(new["claim"]["fix"]["issue_revision"], first["claim"]["fix"]["issue_revision"]);
    assert_ne!(f.grant_line(&token, "CHECK-1"), before);
    f.no(COD, &["take", ID, &token, &f.queue(), "CHECK-1"], "named RELEASE");
    f.take(&token);
}

#[test]
fn changed_folder_guards_busy_refresh_and_keeps_original_pass_receipt() {
    let f = tracked_fixture();
    let token = checkout(&f);
    let ready = f.ok(CLA, &["ready", ID, &token, CASE, REPAIR]);
    f.take(&token);
    let old_revision = f.key(ID);
    f.put(REVIEW, "# Review\n\n[Overview](README.md)\n\nChanged while verifying.\n");
    let current_revision = f.key(ID);
    f.no(CLA, &["refresh", ID, &token, &current_revision], "Finish the active verification");
    f.no(CLA, &["release", ID, &token, REVIEW, &current_revision], "checkout phase");
    f.original("pass");
    let raw = std::fs::read(f.0.join(RES)).unwrap();
    let pass = f.ok(COD, &["pass", ID, &token, "CHECK-1", RES]);
    assert_eq!(last_message(&f), RES);
    let receipt = &pass["claim"]["receipt"];
    assert_eq!(receipt["requires_issue_rereview"], true);
    assert_eq!(receipt["requires_independent_review"], true);
    assert_eq!(receipt["reviewed_issue_revision"], ready["claim"]["fix"]["issue_revision"]);
    f.no(CLA, &["release", ID, &token, REVIEW], "requires issue re-review");
    f.no(CLA, &["release", ID, &token, REVIEW, &current_revision], "Refresh the checkout");
    let refreshed = f.ok(CLA, &["refresh", ID, &token, &current_revision]);
    assert_eq!(last_message(&f), OVERVIEW);
    assert_eq!(refreshed["claim"]["receipt"], pass["claim"]["receipt"]);
    assert_eq!(refreshed["claim"]["fix"], ready["claim"]["fix"]);
    assert_eq!(refreshed["claim"]["job"], pass["claim"]["job"]);
    f.no(CLA, &["release", ID, &token, REVIEW], "requires issue re-review");
    f.no(CLA, &["release", ID, &token, REVIEW, &old_revision], "exact current reviewed revision");
    f.no(CLA, &["release", ID, &token, VERIFY, &current_revision], "canonical issue pointer");
    f.no(COD, &["release", ID, &token, REVIEW, &current_revision], "checkout owner");
    let released = f.ok(CLA, &["release", ID, &token, REVIEW, &current_revision]);
    assert_eq!(released["disposition"], "relinquished_without_verification_credit");
    assert_eq!(&released["retained_receipt"], receipt);
    assert!(released["claim"].is_null());
    assert_eq!(last_message(&f), REVIEW);
    assert_eq!(std::fs::read(f.0.join(RES)).unwrap(), raw);
    let fresh = f.ok(CLA, &["checkout", ID, &current_revision, FILE]);
    assert_ne!(fresh["claim"]["token"], token.as_str());
    assert!(fresh["claim"]["receipt"].is_null());
}

#[test]
fn unchanged_issue_receipt_stays_eligible_for_release_after_refresh() {
    let f = tracked_fixture();
    let token = checkout(&f);
    f.ok(CLA, &["ready", ID, &token, CASE, REPAIR]);
    f.take(&token);
    f.original("pass");
    let pass = f.ok(COD, &["pass", ID, &token, "CHECK-1", RES]);
    assert_eq!(pass["claim"]["receipt"]["requires_issue_rereview"], false);
    let refreshed = f.ok(CLA, &["refresh", ID, &token, &f.key(ID)]);
    assert_eq!(refreshed["claim"]["receipt"], pass["claim"]["receipt"]);
    f.no(CLA, &["release", ID, &token, REVIEW, &f.key(ID)], "Expected a stale issue receipt");
    f.ok(CLA, &["release", ID, &token, REVIEW]);
}
