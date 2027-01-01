mod support;
use support::*;
#[test]
fn address_and_acknowledge() {
    let f = Fixture::new();
    let q = f.ok(COD, &["request", "Future builds only"]);
    let inbox = f.ok(CLA, &["inbox"]);
    assert_eq!(inbox["request"]["request"], q["posted"]);
    assert_eq!(inbox["messages"], serde_json::json!([]));
    let first = f.ok(COD, &["send", "Can you review the patch?\nSecond line", ID]);
    let n = first["posted"].to_string();
    assert_eq!(f.ok(CLA, &["inbox"])["messages"][0]["id"], first["posted"]);
    f.no(COD, &["ack", &n], "No such incoming");
    f.ok(CLA, &["ack", &n]);
    f.ok(CLA, &["ack", &n]);
    assert_eq!(
        f.ok(CLA, &["inbox"])["messages"].as_array().unwrap().len(),
        0
    );
    f.ok(CLA, &["send", "Reviewed", ID]);
    assert_eq!(f.ok(COD, &["inbox"])["messages"][0]["text"], "Reviewed");
    assert_eq!(
        f.ok(COD, &["history", ID])["messages"]
            .as_array()
            .unwrap()
            .len(),
        2
    );
    assert_eq!(f.ok(CLA, &["issues"])["open"], 2);
    f.no(CLA, &["send", "hello", "WS-653"], "No open issue");
}
