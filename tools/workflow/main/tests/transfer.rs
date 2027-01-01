mod support;
use support::*;
#[test]
fn require_current_release() {
    let f = Fixture::new();
    let key = f.ok(COD, &["request", "Future builds and testing"])["posted"]
        .as_str()
        .unwrap()
        .to_string();
    f.no(CLA, &["request", "other"], "Only Codex");
    f.no(COD, &["request", "again"], "already exists");
    f.no(
        COD,
        &["reply", &key, "released", "r", "e", "none"],
        "Claude reply",
    );
    f.no(
        CLA,
        &["reply", "stale", "released", "r", "e", "none"],
        "request ID",
    );
    f.no(
        CLA,
        &["reply", &key, "released", "<batch>", "e", "none"],
        "placeholders",
    );
    f.ok(
        CLA,
        &["reply", &key, "acknowledged", "r", "running", "one more"],
    );
    let s = f.ok(COD, &["status"]);
    let sig = s["reply_key"].as_str().unwrap();
    f.no(COD, &["accept", &key, sig, &f.queue()], "released reply");
    f.ok(
        CLA,
        &["reply", &key, "released", "r", "originals audited", "none"],
    );
    let s = f.ok(CLA, &["status"]);
    let released = s["reply_key"].as_str().unwrap();
    f.no(COD, &["accept", &key, sig, &f.queue()], "released reply");
    f.no(CLA, &["accept", &key, released, &f.queue()], "Only Codex");
    f.no(
        COD,
        &["accept", &key, released, "old-queue"],
        "released reply",
    );
    f.ok(COD, &["accept", &key, released, &f.queue()]);
    assert_eq!(f.ok(CLA, &["status"])["build_lead"], COD);
    f.no(
        CLA,
        &["reply", &key, "acknowledged", "x", "y", "z"],
        "final",
    );
    f.put(".data/team/Main/reply.json",r#"{"request":"different","from":"claude-example","state":"released","batch":"x","evidence":"yes","pending":"none"}"#);
    f.no(COD, &["status"], "Invalid handoff");
}
