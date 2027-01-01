mod support;
use serde_json::{Value, json};
use std::{io::Write, process::Stdio};
use support::*;
#[test]
fn address_both_chats_through_stdio() {
    let f = Fixture::new();
    for (who, action, args) in [
        (CLA, "send", vec!["test message", ID]),
        (COD, "inbox", vec![]),
    ] {
        let mut p = f
            .command(who, &["mcp"])
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        let mut input = p.stdin.take().unwrap();
        writeln!(input, "malformed").unwrap();
        for packet in [
            json!({"jsonrpc":"2.0","id":0,"method":"tools/list"}),
            json!({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"example","version":"1"}}}),
            json!({"jsonrpc":"2.0","method":"notifications/initialized"}),
            json!({"jsonrpc":"2.0","id":2,"method":"tools/list"}),
            json!({"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"wreckshop_main","arguments":{"action":action,"args":args}}}),
            json!({"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"wreckshop_main","arguments":{"action":"exec","args":["no"]}}}),
            json!({"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"wreckshop_main","arguments":{"action":"ack","args":["999"]}}}),
        ] {
            writeln!(input, "{packet}").unwrap();
        }
        drop(input);
        let o = p.wait_with_output().unwrap();
        assert!(o.status.success());
        let r: Vec<Value> = String::from_utf8(o.stdout)
            .unwrap()
            .lines()
            .map(|s| serde_json::from_str(s).unwrap())
            .collect();
        assert_eq!(r.len(), 7);
        assert_eq!(r[0]["error"]["code"], -32700);
        assert_eq!(r[1]["error"]["code"], -32002);
        assert_eq!(r[2]["result"]["protocolVersion"], "2025-11-25");
        assert_eq!(r[3]["result"]["tools"][0]["name"], "wreckshop_main");
        assert_eq!(r[4]["result"]["isError"], false);
        if who == COD {
            assert!(
                r[4]["result"]["content"][0]["text"]
                    .as_str()
                    .unwrap()
                    .contains("test message")
            );
        }
        assert_eq!(r[5]["error"]["code"], -32602);
        assert_eq!(r[6]["result"]["isError"], true);
    }
}
