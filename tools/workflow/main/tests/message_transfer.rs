mod support;
use support::*;
#[test]
fn codex_repairs_notify_claude_before_and_after_transfer() {
    for passed in [false, true] {
        let f = Fixture::new();
        let checkout = f.ok(COD, &["checkout", ID, &f.key(ID), FILE]);
        let token = checkout["claim"]["token"].as_str().unwrap();
        f.put(FILE, "after");
        let ready = f.ok(COD, &["ready", ID, token, CASE, "reviewed"]);
        let plan = f.ok(COD, &["plan"]);
        assert_eq!(plan["accepted"], false);
        assert_eq!(plan["execution_authority"], false);
        assert_eq!(plan["by_selector"][CASE][0], ID);
        f.no(COD, &["link", ID, token, "CHECK-1"], "Waiting for Claude");
        assert_eq!(f.ok(CLA, &["inbox"])["messages"][1]["id"], ready["message"]);

        f.lead();
        f.take(token);
        let result = if passed {
            f.original("pass");
            f.ok(COD, &["pass", ID, token, "CHECK-1", RES])
        } else {
            f.ok(COD, &["fail", ID, token, "CHECK-1", "preserved failure"])
        };
        let inbox = f.ok(CLA, &["inbox"]);
        let updates: Vec<_> = inbox["messages"]
            .as_array()
            .unwrap()
            .iter()
            .filter(|m| m["issue"] == ID)
            .collect();
        assert_eq!(updates.len(), 4);
        assert!(updates[2]["text"].as_str().unwrap().contains("CHECK-1"));
        assert_eq!(updates[3]["id"], result["message"]);
        assert_eq!(result["claim"]["owner"], COD);
        assert_eq!(f.ok(COD, &["inbox"])["messages"], serde_json::json!([]));
    }
}
