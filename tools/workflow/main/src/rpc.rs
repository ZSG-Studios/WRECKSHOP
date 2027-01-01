use crate::{
    Result,
    desk::{Desk, Side, note, operational_reference},
    workspace::{Workspace, issue_id, now},
};
use serde_json::{Value, json};
use std::{
    io::{self, BufRead, Write},
    path::Path,
};

const ACTIONS: &[&str] = &[
    "status", "plan", "link", "issues", "send", "inbox", "ack", "history", "checkout", "ready",
    "refresh", "take", "pass", "fail", "release", "request", "reply", "accept",
];
pub fn help() -> &'static str {
    "Local WRECKSHOP MAIN inbox. One argument per field. No commands run from messages.
status | issues [ID] | inbox | history [ID] | send TEXT [ID] | ack MESSAGE_ID
For tracked issues, send an exact issue-document or operational receipt path. Author issue notes in the issue folder.
checkout ID REVISION PATH... | ready ID TOKEN SELECTOR SUMMARY [BUILD_NOTE]
SELECTOR is an exact ordered SUITE/CASE[+SUITE/CASE...] list of distinct selectors, up to 4096 bytes total. Pass it as one argument for one batch.
Declaration order binds the ready/grant string. Proof indices are returned in request order.
The batch may deduplicate claims, run in a different order, or cover cases via a suite.
refresh ID TOKEN REVISION | release ID TOKEN REASON
After refreshing a stale receipt: release ID TOKEN REVIEW_PATH CURRENT_REVISION (relinquishes without verification credit).
Codex only: request TEXT | accept REQUEST REPLY_KEY QUEUE
Claude only: reply REQUEST acknowledged|released BATCH EVIDENCE PENDING
Codex only: plan | link ID TOKEN RELEASE (draft association, no approval)
Codex only: take ID TOKEN QUEUE RELEASE | pass ID TOKEN RELEASE RESULT_PATH | fail ID TOKEN RELEASE REASON
Check the current queue and holds before editing, releasing or running. A checkout records intent only.
A pass links an ordinary receipt for review. The register and project launchers remain separate."
}

fn message_topic(workspace: &Workspace, explicit: Option<&str>, text: &str) -> Result<Option<String>> {
    if workspace.has_issue_folders()
        && let Some(path) = text.strip_prefix("markdowns/issues/")
    {
        let (id, _) = path.split_once('/').ok_or("Expected an exact issue document path")?;
        if explicit.is_some_and(|expected| expected != id) {
            return Err("Operational reference names a different tracked issue".into());
        }
        if !workspace.tracked(id) || !operational_reference(Some(id), text) {
            return Err("Expected an exact document path for a tracked issue".into());
        }
        return Ok(Some(id.to_owned()));
    }
    let mut topic = explicit.map(str::to_owned);
    for word in text.split(|ch: char| !ch.is_ascii_alphanumeric() && ch != '-') {
        let candidate = word.to_ascii_uppercase();
        if issue_id(&candidate) && workspace.tracked(&candidate) {
            if topic.as_ref().is_some_and(|named| named != &candidate) {
                return Err("Operational reference names a different tracked issue".into());
            }
            topic = Some(candidate);
        }
    }
    Ok(topic)
}

pub fn invoke(root: &Path, side: Side, cmd: &str, args: Vec<String>) -> Result<Value> {
    if !ACTIONS.contains(&cmd) {
        return Err(help().into());
    }
    let mut desk = Desk::open(Workspace::open(root)?, side)?;
    if desk.w.stopped()
        && !matches!(
            cmd,
            "status" | "inbox" | "history" | "issues" | "ack" | "release" | "fail"
        )
    {
        return Err("USER STOP in the active queue".into());
    }
    match (cmd, args.as_slice()) {
        ("status", []) => Ok(desk.status()),
        ("plan", []) => desk.plan(),
        ("link", [id, token, release]) => desk.link(id, token, release),
        ("issues", []) => {
            let ids:Vec<_>=desk.w.rows.keys().map(|id|json!({
                "id":id,"revision":desk.w.revision(id).ok(),"checkout":desk.state.claims.get(id).map(|c|c.owner),
                "summary":desk.w.rows[id].lines().next().unwrap_or("").split('|').nth(2).unwrap_or("").trim().chars().take(112).collect::<String>()
            })).collect();
            Ok(json!({"open":ids.len(),"issues":ids,"queue":desk.w.queue_id}))
        }
        ("issues", [id]) => {
            if let Some(row) = desk.w.rows.get(id) {
                let mut result = desk.issue(id)?;
                result["open"] = json!(true);
                if let Some((_, context)) = row.split_once('\n') {
                    result["context"] = json!(context);
                    result["document"] = json!(desk.w.issue_document(id));
                }
                Ok(result)
            } else if let Some(document) = desk.w.issue_document(id) {
                let context = ["overview", "repair", "review", "verification"]
                    .into_iter()
                    .filter_map(|section| document[section].as_str())
                    .collect::<Vec<_>>()
                    .join("\n\n");
                Ok(json!({"id":id,"open":false,"claim":desk.state.claims.get(id),"context":context,"document":document}))
            } else if let Some(claim) = desk.state.claims.get(id) {
                Ok(json!({"id":id,"open":false,"claim":claim}))
            } else {
                desk.issue(id)
            }
        }
        ("inbox", []) => {
            let s = desk.status();
            Ok(
                json!({"handoff":s["handoff"],"request":s["request"],"reply":s["reply"],"messages":s["inbox"]}),
            )
        }
        ("send", [text, ..]) if args.len() <= 2 => {
            let text = note(text)?;
            let topic = message_topic(&desk.w, args.get(1).map(String::as_str), &text)?;
            let id = topic.as_deref();
            if let Some(key) = id
                && !desk.w.tracked(key)
            {
                desk.w.revision(key)?;
            }
            let n = desk.send(side.peer(), id, text)?;
            desk.commit(id.unwrap_or(""))?;
            Ok(json!({"posted":n,"to":side.peer()}))
        }
        ("ack", [number]) => {
            let id: u64 = number.parse().map_err(|_| "Expected message number")?;
            let m = desk
                .state
                .messages
                .iter_mut()
                .find(|m| m.id == id && m.to == side)
                .ok_or("No such incoming message")?;
            m.read.get_or_insert_with(now);
            desk.commit("")?;
            Ok(json!({"read":id}))
        }
        ("history", []) | ("history", [_]) => {
            let mut messages: Vec<_> = desk
                .state
                .messages
                .iter()
                .rev()
                .filter(|m| args.is_empty() || m.issue.as_ref() == args.first())
                .take(100)
                .collect();
            messages.reverse();
            Ok(json!({"messages":messages}))
        }
        ("checkout", [id, revision, paths @ ..]) => desk.checkout(id, revision, paths),
        ("ready" | "refresh" | "release" | "take" | "pass" | "fail", a) => desk.repair(cmd, a),
        ("request" | "reply" | "accept", a) => desk.handoff(cmd, a),
        _ => Err(help().into()),
    }
}

const PROTOCOLS: &[&str] = &["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"];

fn respond(root: &Path, side: Side, req: &Value, ready: &mut u8) -> Option<Value> {
    let id = req["id"].clone();
    let err = |code: i32, why: &str| {
        Some(json!({"jsonrpc":"2.0","id":id,"error":{"code":code,"message":why}}))
    };
    let result = |v: Value| Some(json!({"jsonrpc":"2.0","id":id,"result":v}));
    if req["jsonrpc"] != "2.0" || !req["method"].is_string() {
        return err(-32600, "Invalid request");
    }
    let method = req["method"].as_str()?;
    if req.get("id").is_none() {
        if method == "notifications/initialized" && *ready == 1 {
            *ready = 2;
        }
        return None;
    }
    if !(id.is_string() || id.is_i64() || id.is_u64()) {
        return err(-32600, "Invalid request ID");
    }
    let params = &req["params"];
    match method {
        "initialize" if *ready == 0 => {
            let Some(v) = params["protocolVersion"].as_str() else {
                return err(-32602, "Missing protocol version");
            };
            *ready = 1;
            result(
                json!({"protocolVersion":if PROTOCOLS.contains(&v){v}else{PROTOCOLS[0]},
                "capabilities":{"tools":{}},"serverInfo":{"name":"wreckshop-main","version":env!("CARGO_PKG_VERSION")}}),
            )
        }
        "ping" => result(json!({})),
        _ if *ready != 2 => err(-32002, "Initialize this session first"),
        "tools/list" => result(json!({"tools":[{
            "name":"wreckshop_main","description":format!("Current MAIN role {:?}. {}",side,help()),
            "inputSchema":{"type":"object","additionalProperties":false,"required":["action"],"properties":{
                "action":{"type":"string","enum":ACTIONS},"args":{"type":"array","items":{"type":"string"}}}}
        }]})),
        "tools/call" if params["name"] == "wreckshop_main" => {
            let fields = &params["arguments"];
            let Some(cmd) = fields["action"].as_str() else {
                return err(-32602, "Expected action");
            };
            if !ACTIONS.contains(&cmd)
                || fields
                    .as_object()?
                    .keys()
                    .any(|k| k != "action" && k != "args")
            {
                return err(-32602, "Invalid action or arguments");
            }
            let args = match fields.get("args") {
                None => Vec::new(),
                Some(v) => match serde_json::from_value::<Vec<String>>(v.clone()) {
                    Ok(a) => a,
                    Err(_) => return err(-32602, "Expected an array of strings"),
                },
            };
            let (is_error, text) = match invoke(root, side, cmd, args) {
                Ok(v) => (false, v.to_string()),
                Err(e) => (true, e),
            };
            result(json!({"isError":is_error,"content":[{"type":"text","text":text}]}))
        }
        "tools/call" => err(-32602, "Unknown tool"),
        _ => err(-32601, "Method not found"),
    }
}

pub fn serve(root: &Path, side: Side) -> Result<()> {
    let mut ready = 0;
    let mut out = io::stdout().lock();
    for line in io::stdin().lock().lines() {
        let line = line.map_err(|e| e.to_string())?;
        let reply = match serde_json::from_str::<Value>(&line) {
            Ok(req) => respond(root, side, &req, &mut ready),
            Err(_) => Some(
                json!({"jsonrpc":"2.0","id":null,"error":{"code":-32700,"message":"Parse error"}}),
            ),
        };
        if let Some(r) = reply {
            writeln!(out, "{r}")
                .and_then(|_| out.flush())
                .map_err(|e| e.to_string())?;
        }
    }
    Ok(())
}
