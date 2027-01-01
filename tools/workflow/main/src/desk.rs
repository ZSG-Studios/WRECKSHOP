use crate::{
    Result,
    workspace::{Workspace, digest, issue_id, now, text_key},
};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::collections::BTreeMap;

#[derive(Clone, Copy, Debug, PartialEq, Eq, Ord, PartialOrd, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Side {
    Codex,
    Claude,
}
impl Side {
    pub fn peer(self) -> Self {
        match self {
            Self::Codex => Self::Claude,
            Self::Claude => Self::Codex,
        }
    }
    pub fn codex(self) -> Result<()> {
        if self != Self::Codex {
            Err("Only Codex MAIN handles verification".into())
        } else {
            Ok(())
        }
    }
}
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
pub struct Pair {
    pub codex: String,
    pub claude: String,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct Message {
    pub id: u64,
    at: u64,
    from: Side,
    pub to: Side,
    pub issue: Option<String>,
    text: String,
    pub read: Option<u64>,
}

pub type Files = BTreeMap<String, Option<String>>;

#[derive(Debug, Serialize, Deserialize)]
pub struct Claim {
    pub owner: Side,
    pub token: String,
    pub since: u64,
    pub row: String,
    pub before: Files,
    pub fix: Option<Fix>,
    pub job: Option<Job>,
    pub receipt: Option<Value>,
    #[serde(default)]
    pub attempted: Vec<String>,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct Fix {
    pub files: Files,
    pub selector: String,
    pub summary: String,
    #[serde(default)]
    pub build: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub issue_revision: Option<String>,
}
impl Fix {
    pub fn binding(&self) -> String {
        digest(&serde_json::to_vec(self).expect("serializable work specification"))
    }
}

#[derive(Debug, Serialize, Deserialize)]
pub struct Job {
    pub release: String,
    pub queue: String,
    pub at: u64,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct State {
    version: u8,
    pair: Pair,
    serial: u64,
    accepted: Option<String>,
    pub messages: Vec<Message>,
    pub claims: BTreeMap<String, Claim>,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct Request {
    pub version: u8,
    pub request: String,
    pub codex: String,
    pub claude: String,
    pub from: Side,
    pub to: Side,
    pub body: String,
    pub reply: String,
    #[serde(default)]
    pub sent_utc: String,
}

#[derive(Debug, Serialize, Deserialize)]
pub struct Reply {
    pub request: String,
    pub from: String,
    pub state: String,
    pub batch: String,
    pub evidence: String,
    pub pending: String,
}

pub struct Desk {
    pub w: Workspace,
    pub side: Side,
    pub state: State,
    pub request: Option<Request>,
    pub reply: Option<Reply>,
}
pub fn note(s: &str) -> Result<String> {
    if s.trim().is_empty() || s.len() > 4096 || s.contains('\0') {
        return Err("Expected a short nonempty message (at most 4096 UTF-8 bytes)".into());
    }
    Ok(s.trim().to_owned())
}

pub(crate) fn operational_reference(issue: Option<&str>, text: &str) -> bool {
    let text = text.trim();
    if let Some(path) = text.strip_prefix("markdowns/issues/") {
        return path.split_once('/').is_some_and(|(id, file)| {
            id.len() == 6
                && issue_id(id)
                && issue.is_none_or(|expected| expected == id)
                && matches!(file, "README.md" | "repair.md" | "review.md" | "verification.md")
        });
    }
    if let Some((kind, value)) = text.split_once(':') {
        return match kind {
            "sha256" => value.len() == 64 && value.bytes().all(|byte| byte.is_ascii_hexdigit()),
            "release" => {
                !value.is_empty()
                    && value.len() <= 96
                    && value.bytes().all(|byte| {
                        byte.is_ascii_uppercase() || byte.is_ascii_digit() || byte == b'-'
                    })
            }
            _ => false,
        };
    }
    (text.starts_with(".data/team/")
        || text.starts_with(".data/validation/")
        || text.starts_with(".data/tmp/"))
        && text.split('/').all(|part| {
            !part.is_empty()
                && !matches!(part, "." | "..")
                && part.bytes().all(|byte| byte.is_ascii_alphanumeric() || b"._-".contains(&byte))
        })
        && text.rsplit_once('.').is_some_and(|(_, extension)| {
            matches!(extension, "json" | "jsonl" | "log" | "sha256")
        })
}

impl Desk {
    pub fn open(w: Workspace, side: Side) -> Result<Self> {
        let state: State = w.read_json("state.json")?.unwrap_or_else(|| State {
            version: 1,
            pair: w.pair.clone(),
            serial: 0,
            accepted: None,
            messages: Vec::new(),
            claims: BTreeMap::new(),
        });
        if state.version != 1 || state.pair != w.pair {
            return Err("Stored MAIN pair or schema changed. Reconcile prior owners first.".into());
        }
        let request: Option<Request> = w.read_json("request.json")?;
        let reply: Option<Reply> = w.read_json("reply.json")?;
        if let Some(r) = &request {
            if r.version != 1
                || r.from != Side::Codex
                || r.to != Side::Claude
                || r.claude != w.pair.claude
                || r.codex != w.pair.codex
                || r.request.trim().is_empty()
            {
                return Err("Request does not match the two current MAIN chats".into());
            }
        }
        if let Some(r) = &reply {
            if r.from != w.pair.claude
                || Some(&r.request) != request.as_ref().map(|q| &q.request)
                || !matches!(r.state.as_str(), "acknowledged" | "released")
                || [&r.evidence, &r.batch, &r.pending]
                    .iter()
                    .any(|s| note(s).is_err() || s.trim_start().starts_with('<'))
            {
                return Err("Invalid handoff reply. Check the sender, request, phase and all evidence fields.".into());
            }
        }
        Ok(Self {
            w,
            side,
            state,
            request,
            reply,
        })
    }

    pub fn commit(&self, id: &str) -> Result<()> {
        self.w.check_live(id)?;
        self.w.save("state.json", &self.state)
    }

    pub fn serial(&mut self) -> Result<u64> {
        self.state.serial = self
            .state
            .serial
            .checked_add(1)
            .ok_or("Mailbox counter exhausted")?;
        Ok(self.state.serial)
    }

    pub fn send(&mut self, to: Side, issue: Option<&str>, text: String) -> Result<u64> {
        let text = self.operational_note(issue, &text)?;
        self.record_message(to, issue, text)
    }

    fn record_message(&mut self, to: Side, issue: Option<&str>, text: String) -> Result<u64> {
        let id = self.serial()?;
        self.state.messages.push(Message {
            id,
            at: now(),
            from: self.side,
            to,
            issue: issue.map(String::from),
            text,
            read: None,
        });
        Ok(id)
    }

    fn operational_note(&self, issue: Option<&str>, text: &str) -> Result<String> {
        let text = note(text)?;
        if !self.w.has_issue_folders() {
            return Ok(text);
        }
        if let Some((id, _)) = text
            .strip_prefix("markdowns/issues/")
            .and_then(|path| path.split_once('/'))
            && !self.canonical_issue(id)
        {
            return Err("Issue document is outside the tracked issue folders".into());
        }
        let mut topic = issue.map(str::to_owned);
        for word in text.split(|ch: char| !ch.is_ascii_alphanumeric() && ch != '-') {
            if word.len() != 6 {
                continue;
            }
            let id = word.to_ascii_uppercase();
            if issue_id(&id) && self.canonical_issue(&id) {
                if topic.as_ref().is_some_and(|named| named != &id) {
                    return Err("Operational reference names a different tracked issue".into());
                }
                topic = Some(id);
            }
        }
        let canonical_topic = topic.as_deref().filter(|id| self.canonical_issue(id));
        if !operational_reference(canonical_topic, &text) {
            return Err("Use markdowns/issues/ for issue notes. Record only an issue document or operational reference.".into());
        }
        Ok(text)
    }

    fn canonical_issue(&self, id: &str) -> bool {
        self.w.tracked(id)
    }

    fn handoff_key(&self) -> Option<String> {
        let r = self.reply.as_ref()?;
        let q = self.request.as_ref()?;
        Some(digest(&serde_json::to_vec(&(q, r)).ok()?))
    }

    pub fn leading(&self) -> bool {
        self.reply.as_ref().is_some_and(|r| r.state == "released")
            && self.state.accepted.is_some()
            && self.state.accepted == self.handoff_key()
    }

    pub fn lead(&self) -> Result<()> {
        self.side.codex()?;
        if !self.leading() {
            return Err("Waiting for Claude MAIN release and Codex MAIN acceptance".into());
        }
        Ok(())
    }

    pub fn status(&self) -> Value {
        let phase = if self.leading() {
            "accepted"
        } else if let Some(r) = &self.reply {
            &r.state
        } else if self.request.is_some() {
            "requested"
        } else {
            "unassigned"
        };
        let unread: Vec<_> = self
            .state
            .messages
            .iter()
            .filter(|m| m.to == self.side && m.read.is_none())
            .collect();
        let claims:BTreeMap<_,_>=self.state.claims.iter().map(|(id,c)| (id,json!({
            "owner":c.owner,"token":c.token,"paths":c.before.keys().collect::<Vec<_>>(),
            "stage":if c.receipt.is_some(){"review"}else if c.job.is_some(){"testing"}else if c.fix.is_some(){"ready"}else{"editing"},
            "open":self.w.rows.contains_key(id),"selector":c.fix.as_ref().map(|f|&f.selector),
            "row_changed":self.w.rows.get(id).map(|s|text_key(s)).as_ref()!=Some(&c.row)
        }))).collect();
        json!({"side":self.side,"pair":self.w.pair,"queue":self.w.queue_id,
            "open":self.w.rows.len(),"handoff":phase,"request":self.request,"reply":self.reply,
            "reply_key":self.handoff_key(),"build_lead":self.leading().then_some(Side::Codex),
            "queue_stop":self.w.stopped(),"claims":claims,"inbox":unread})
    }

    pub fn handoff(&mut self, cmd: &str, a: &[String]) -> Result<Value> {
        if cmd == "request" && a.len() == 1 {
            self.side.codex()?;
            if self.request.is_some() {
                return Err("A handoff already exists. Read status first.".into());
            }
            let t = now();
            let q=Request{version:1,request:format!("WS-MAIN-{t}"),codex:self.w.pair.codex.clone(),
                claude:self.w.pair.claude.clone(),from:Side::Codex,to:Side::Claude,body:self.operational_note(None,&a[0])?,
                reply:"Respond with reply REQUEST acknowledged|released BATCH EVIDENCE PENDING. Preserve running work and release in Queue.md first.".into(),
                sent_utc:format!("{t} ms since Unix epoch")};
            self.w.check_live("")?;
            self.w.save("request.json", &q)?;
            return Ok(json!({"posted":q.request}));
        }
        let q = self.request.as_ref().ok_or("No handoff request")?;
        if a.first() != Some(&q.request) {
            return Err("Check the handoff request ID".into());
        }
        match cmd {
            "reply" if self.side == Side::Claude && a.len() == 5 => {
                if self.reply.as_ref().is_some_and(|r| r.state == "released")
                    || !matches!(a[1].as_str(), "acknowledged" | "released")
                {
                    return Err(
                        "Expected acknowledged or released. A released handoff is final.".into(),
                    );
                }
                if a[2..].iter().any(|s| s.trim_start().starts_with('<')) {
                    return Err("Replace all placeholders".into());
                }
                let r = Reply {
                    request: q.request.clone(),
                    from: self.w.pair.claude.clone(),
                    state: a[1].clone(),
                    batch: self.operational_note(None, &a[2])?,
                    evidence: self.operational_note(None, &a[3])?,
                    pending: self.operational_note(None, &a[4])?,
                };
                self.w.check_live("")?;
                self.w.save("reply.json", &r)?;
                Ok(json!({"reply":r}))
            }
            "accept" if a.len() == 3 => {
                self.side.codex()?;
                if self.leading()
                    || !self.reply.as_ref().is_some_and(|r| r.state == "released")
                    || self.handoff_key().as_ref() != Some(&a[1])
                    || a[2] != self.w.queue_id
                {
                    return Err("Require the current released reply and reviewed queue, accepted exactly once".into());
                }
                self.state.accepted = self.handoff_key();
                let message = if self.w.has_issue_folders() {
                    "authority:accepted".into()
                } else {
                    format!("Accepted future build and test coordination for {}. Individual releases still required.",a[0])
                };
                self.record_message(Side::Claude, None, message)?;
                self.commit("")?;
                Ok(json!({"build_lead":"codex","accepted":a[0]}))
            }
            _ => Err(
                "Expected Codex request/accept or Claude reply with the required arguments".into(),
            ),
        }
    }

    pub fn issue(&self, id: &str) -> Result<Value> {
        Ok(
            json!({"id":id,"revision":self.w.revision(id)?,"row":self.w.rows[id],"claim":self.state.claims.get(id),
            "row_changed":self.state.claims.get(id).is_some_and(|c|text_key(&self.w.rows[id])!=c.row)}),
        )
    }

    pub fn verify_token(&self, id: &str, token: &str) -> Result<&Claim> {
        let claim = self.state.claims.get(id).ok_or("No checkout")?;
        if claim.token != token {
            return Err("Stale checkout token".into());
        }
        Ok(claim)
    }

    pub fn snapshot(&self, paths: &[String]) -> Result<Files> {
        paths
            .iter()
            .map(|p| self.w.source(p).map(|hash| (p.clone(), hash)))
            .collect()
    }

    pub fn checkout(&mut self, id: &str, revision: &str, paths: &[String]) -> Result<Value> {
        if self.w.revision(id)? != revision {
            return Err("Stale issue or queue. Review issues ID again".into());
        }
        if self.state.claims.contains_key(id) {
            return Err("Issue already checked out".into());
        }
        if paths.is_empty() || paths.len() > 64 {
            return Err("Specify 1–64 exact source files".into());
        }
        let mut used: Vec<_> = self
            .state
            .claims
            .values()
            .flat_map(|c| c.before.keys())
            .map(|p| p.to_ascii_lowercase())
            .collect();
        for p in paths {
            let name = p.to_ascii_lowercase();
            if used.iter().any(|k| {
                name == *k
                    || name.starts_with(&format!("{k}/"))
                    || k.starts_with(&format!("{name}/"))
            }) {
                return Err(format!("Overlapping file reservation: {p}"));
            }
            used.push(name);
        }
        let before = self.snapshot(paths)?;
        let token = format!("{}-{}-{}", self.serial()?, now(), text_key(revision));
        let c = Claim {
            owner: self.side,
            token: token.clone(),
            since: now(),
            row: text_key(&self.w.rows[id]),
            before,
            fix: None,
            job: None,
            receipt: None,
            attempted: Vec::new(),
        };
        self.state.claims.insert(id.to_string(), c);
        let reference = if self.canonical_issue(id) {
            format!("markdowns/issues/{id}/README.md")
        } else {
            format!("Checked out {id} for {}", paths.join(", "))
        };
        self.send(self.side.peer(), Some(id), reference)?;
        self.commit(id)?;
        self.issue(id)
    }
}
