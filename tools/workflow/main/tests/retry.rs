mod support;
use support::*;
#[test]
fn retain_the_writer_after_failure() {
    let f = Fixture::new();
    f.lead();
    let t = f.edit();
    f.take(&t);
    f.no(COD, &["fail", ID, &t, "OLD", "mismatch"], "Wrong release");
    f.ok(
        COD,
        &["fail", ID, &t, "CHECK-1", "launch failed, record retained"],
    );
    assert_eq!(f.ok(COD, &["issues", ID])["claim"]["owner"], CLA);
    f.no(
        COD,
        &["take", ID, &t, &f.queue(), "CHECK-1"],
        "mark the fix ready",
    );
    f.ok(CLA, &["ready", ID, &t, CASE, "corrected fixture"]);
    f.put(
        ".data/team/Queue.md",
        &format!("**REVOKED CHECK-1**\n{QUEUE}"),
    );
    f.no(
        COD,
        &["take", ID, &t, &f.queue(), "CHECK-1"],
        "named RELEASE",
    );
    f.put(
        ".data/team/Queue.md",
        &format!("# Queue\n**USER STOP**\n{QUEUE}"),
    );
    assert_eq!(f.ok(CLA, &["status"])["queue_stop"], true);
    f.no(COD, &["take", ID, &t, &f.queue(), "CHECK-1"], "USER STOP");
    f.put(".data/team/Sessions.md","## Claude Code sessions (current)\n| WRECKSHOP · MAIN | replacement |\n## Codex threads\n| WRECKSHOP · MAIN | codex-example |\n");
    f.no(CLA, &["status"], "pair or schema");
}
