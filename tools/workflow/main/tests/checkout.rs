mod support;
use std::fs;
use support::*;
#[test]
fn stale_scope_and_checkout_release() {
    let f = Fixture::new();
    let rev = f.key(ID);
    f.put(".data/team/Queue.md", &format!("changed\n{QUEUE}"));
    f.no(CLA, &["checkout", ID, &rev, FILE], "Stale");
    let rev = f.key(ID);
    for path in [
        "../x",
        "C:/x",
        "a/./x",
        "a//x",
        "nul.txt",
        "hello:stream",
        "a/../c",
        "a/b. ",
        "g\\b",
    ] {
        f.no(CLA, &["checkout", ID, &rev, path], "checkout-relative");
    }
    for path in ["old/x", ".DATA/one", ".git/HEAD"] {
        f.no(CLA, &["checkout", ID, &rev, path], "primary project");
    }
    let t = f.edit();
    f.no(
        COD,
        &["checkout", "WS-652", &f.key("WS-652"), "game/FIX.rs"],
        "Overlapping",
    );
    f.ok(
        COD,
        &["checkout", "WS-652", &f.key("WS-652"), "game/next.rs"],
    );
    f.no(COD, &["release", ID, &t, "stale"], "owner");
    f.no(CLA, &["release", ID, "wrong", "stale"], "token");
    f.put(
        "markdowns/issues.md",
        &REGISTER.replace("Scratch", "reviewed"),
    );
    f.no(CLA, &["ready", ID, &t, CASE, "changed"], "Issue changed");
    f.ok(CLA, &["refresh", ID, &t, &f.key(ID)]);
    f.ok(CLA, &["release", ID, &t, "reviewed and waiting"]);
    let t2 = f.edit();
    assert_ne!(t, t2);
    f.no(CLA, &["release", ID, &t, "old"], "Stale checkout");
    assert_eq!(
        fs::read_to_string(f.0.join(".data/team/Queue.md")).unwrap(),
        format!("changed\n{QUEUE}")
    );
}
