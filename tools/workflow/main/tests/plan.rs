mod support;
use support::*;
#[test]
fn group_by_selector_without_running_jobs() {
    let f = Fixture::new();
    f.lead();
    let t = f.edit();
    f.no(CLA, &["plan"], "Only Codex");
    let second = "WS-652";
    let next = f.ok(COD, &["checkout", second, &f.key(second), "game/other.rs"])["claim"]["token"]
        .as_str()
        .unwrap()
        .to_owned();
    f.put("game/other.rs", "other fix");
    f.ok(
        COD,
        &[
            "ready",
            second,
            &next,
            CASE,
            "shared proof",
            "worker rebuild",
        ],
    );
    let p = f.ok(COD, &["plan"]);
    assert_eq!(p["execution_authority"], false);
    assert_eq!(p["by_selector"][CASE].as_array().unwrap().len(), 2);
    assert_eq!(p["ready"][1]["build"], "worker rebuild");
    f.put("game/other.rs", "not reviewed");
    let next = f.ok(COD, &["plan"]);
    assert_eq!(next["ready"][1]["review"], "source changed");
    assert_eq!(next["by_selector"][CASE].as_array().unwrap().len(), 1);
    f.take(&t);
    f.put(
        "markdowns/issues.md",
        &REGISTER.replace("Scratch", "owner updated the note"),
    );
    f.original("pass");
    let r = f.ok(COD, &["pass", ID, &t, "CHECK-1", RES]);
    assert_eq!(r["row_changed"], true);
    f.no(CLA, &["refresh", ID, &t, "old"], "revision");
    let matched = f.ok(CLA, &["refresh", ID, &t, &f.key(ID)]);
    assert_eq!(matched["row_changed"], false);
    assert_eq!(r["claim"]["receipt"], matched["claim"]["receipt"]);
}
