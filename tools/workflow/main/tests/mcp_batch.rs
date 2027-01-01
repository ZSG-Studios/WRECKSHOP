mod support;

use serde_json::{Value, json};
use std::{io::Write, process::Stdio};
use support::{CLA, FILE, Fixture, ID};

#[test]
fn ready_keeps_ordered_batch_as_one_mcp_argument() {
    let fixture = Fixture::new();
    let checkout = fixture.ok(CLA, &["checkout", ID, &fixture.key(ID), FILE]);
    let token = checkout["claim"]["token"].as_str().unwrap();
    fixture.put(FILE, "after");

    let selector = "layout/rust-test-inventory+build-target/record-link";
    let mut child = fixture
        .command(CLA, &["mcp"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut input = child.stdin.take().unwrap();
    for request in [
        json!({
            "jsonrpc": "2.0", "id": 1, "method": "initialize",
            "params": {"protocolVersion": "2025-11-25"}
        }),
        json!({"jsonrpc": "2.0", "method": "notifications/initialized"}),
        json!({"jsonrpc": "2.0", "id": 2, "method": "tools/list"}),
        json!({
            "jsonrpc": "2.0", "id": 3, "method": "tools/call",
            "params": {
                "name": "wreckshop_main",
                "arguments": {"action": "ready", "args": [ID, token, selector, "batch transport"]}
            }
        }),
        json!({
            "jsonrpc": "2.0", "id": 4, "method": "tools/call",
            "params": {"name": "wreckshop_main", "arguments": {"action": "status"}}
        }),
    ] {
        writeln!(input, "{request}").unwrap();
    }
    drop(input);

    let output = child.wait_with_output().unwrap();
    assert!(output.status.success(), "{output:?}");
    let replies: Vec<Value> = String::from_utf8(output.stdout)
        .unwrap()
        .lines()
        .map(|line| serde_json::from_str(line).unwrap())
        .collect();
    assert_eq!(replies.len(), 4);
    assert_eq!(replies[0]["result"]["protocolVersion"], "2025-11-25");

    let tool = &replies[1]["result"]["tools"][0];
    assert_eq!(tool["name"], "wreckshop_main");
    let help = tool["description"].as_str().unwrap();
    assert!(help.contains("SUITE/CASE[+SUITE/CASE...]"));
    assert!(help.contains("distinct selectors, up to 4096 bytes total"));
    assert!(help.contains("Pass it as one argument for one batch."));
    assert!(help.contains("Declaration order binds the ready/grant string."));
    assert!(help.contains("Proof indices are returned in request order."));
    assert!(help.contains("run in a different order, or cover cases via a suite"));

    assert_eq!(replies[2]["id"], 3);
    let ready = &replies[2]["result"];
    assert_eq!(ready["isError"], false, "{ready}");
    assert_eq!(replies[3]["id"], 4);
    let status = &replies[3]["result"];
    assert_eq!(status["isError"], false, "{status}");
    let status: Value = serde_json::from_str(status["content"][0]["text"].as_str().unwrap()).unwrap();
    let claim = &status["claims"][ID];
    assert_eq!(claim["token"], token);
    assert_eq!(claim["owner"], CLA);
    assert_eq!(claim["stage"], "ready");
    assert_eq!(claim["selector"], selector);
}
