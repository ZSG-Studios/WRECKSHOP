use crate::{
    Result,
    desk::{Desk, Fix, Job, note},
    grant::selectors,
    workspace::{now, text_key},
};
use serde_json::{Value, json};

impl Desk {
    pub fn plan(&self) -> Result<Value> {
        self.side.codex()?;
        let mut ready = Vec::new();
        let mut groups = std::collections::BTreeMap::<String, Vec<String>>::new();
        for (id, c) in &self.state.claims {
            let Some(f) = &c.fix else {
                continue;
            };
            if c.job.is_some() {
                continue;
            }
            let reason = if self.w.rows.get(id).is_none_or(|s| text_key(s) != c.row) {
                Some("issue changed")
            } else if self.snapshot(&c.before.keys().cloned().collect::<Vec<_>>())? != f.files {
                Some("source changed")
            } else if !selectors(&f.selector) {
                Some("invalid selector")
            } else {
                None
            };
            if reason.is_none() {
                for member in f.selector.split('+') {
                    groups.entry(member.to_owned()).or_default().push(id.clone());
                }
            }
            ready.push(json!({"id":id,"token":c.token,"owner":c.owner,"selector":f.selector,"build":f.build,
                "binding":f.binding(),"review":reason,"files":f.files,"summary":f.summary}));
        }
        Ok(
            json!({"queue":self.w.queue_id,"accepted":self.leading(),"ready":ready,"by_selector":groups,
            "execution_authority":false}),
        )
    }

    pub fn link(&self, id: &str, token: &str, release: &str) -> Result<Value> {
        self.lead()?;
        let c = self.verify_token(id, token)?;
        let fix = c.fix.as_ref().ok_or("No fix to associate")?;
        if !selectors(&fix.selector) {
            return Err("Expected distinct suite/case selectors joined by + (at most 4096 bytes)".into());
        }
        if c.job.is_some()
            || c.attempted.iter().any(|r| r == release)
            || release.is_empty()
            || release.len() > 96
            || !release
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b"-_.".contains(&b))
        {
            return Err("Use a fresh release for a ready fix".into());
        }
        if self.w.rows.get(id).is_none_or(|s| text_key(s) != c.row)
            || self.snapshot(&c.before.keys().cloned().collect::<Vec<_>>())? != fix.files
        {
            return Err("Review the changed issue or source first".into());
        }
        let request = &self.request.as_ref().ok_or("No handoff")?.request;
        let line = format!(
            "- RELEASE {release} {id} {token} {} {} {request}",
            fix.selector,
            fix.binding()
        );
        Ok(json!({"line":line,"execution_authority":false}))
    }

    // Checkout records coordinate the two MAIN chats. Only the project queue releases work.
    pub fn repair(&mut self, cmd: &str, args: &[String]) -> Result<Value> {
        let [id, token, rest @ ..] = args else {
            return Err("Expected issue ID and checkout token".into());
        };
        let claim = self.verify_token(id, token)?;
        let owner = claim.owner;
        let own = owner == self.side;
        let busy = claim.job.is_some() && claim.receipt.is_none();
        if matches!(cmd, "take" | "pass" | "fail") {
            self.lead()?;
        } else if !own {
            return Err("Only the checkout owner can update the repair".into());
        }
        if matches!(cmd, "ready" | "take") {
            let row = self.w.rows.get(id).ok_or("Issue is no longer open")?;
            if text_key(row) != claim.row {
                return Err(
                    "Issue changed. Review the current row and refresh the checkout.".into(),
                );
            }
        }
        let message = match (cmd, rest) {
            ("refresh", [revision]) => {
                if *revision != self.w.revision(id)? {
                    return Err("Check the current issue and queue revision".into());
                }
                let c = self.state.claims.get_mut(id).unwrap();
                c.row = text_key(&self.w.rows[id]);
                format!("Reviewed {id} against the updated register, retaining prior evidence")
            }
            ("ready", [case, summary, build @ ..])
                if !busy && claim.receipt.is_none() && build.len() <= 1 =>
            {
                if !selectors(case) {
                    return Err("Expected distinct suite/case selectors joined by + (at most 4096 bytes)".into());
                }
                let files = self.snapshot(&claim.before.keys().cloned().collect::<Vec<_>>())?;
                let fix = Fix {
                    files,
                    selector: case.clone(),
                    summary: note(summary)?,
                    build: build.first().map(|s| note(s)).transpose()?,
                };
                self.state.claims.get_mut(id).unwrap().fix = Some(fix);
                format!("{id} ready for Codex verification of {case}. {summary}")
            }
            ("take", [queue, release]) if claim.job.is_none() => {
                let fix = claim
                    .fix
                    .as_ref()
                    .ok_or("Owner must mark the fix ready first")?;
                if self.snapshot(&claim.before.keys().cloned().collect::<Vec<_>>())? != fix.files {
                    return Err(
                        "Inputs changed since ready. Review the fix and submit again.".into(),
                    );
                }
                if claim.attempted.contains(release)
                    || self.w.queue_id != *queue
                    || !self.w.matching_grant(
                        &self.request.as_ref().ok_or("No handoff")?.request,
                        release,
                        id,
                        token,
                        &fix.selector,
                        &fix.binding(),
                    )
                {
                    return Err("Expected a current queue revision and exact named RELEASE".into());
                }
                let msg = format!("Codex picked up {id} for {release} ({})", fix.selector);
                let c = self.state.claims.get_mut(id).unwrap();
                c.attempted.push(release.clone());
                c.job = Some(Job {
                    release: release.clone(),
                    queue: queue.clone(),
                    at: now(),
                });
                msg
            }
            ("fail", [release, reason]) if busy => {
                if *release != claim.job.as_ref().unwrap().release {
                    return Err("Wrong release for this checkout".into());
                }
                let msg = format!(
                    "Returned {id} to its repair owner after {release}. {}",
                    note(reason)?
                );
                let c = self.state.claims.get_mut(id).unwrap();
                c.fix = None;
                c.job = None;
                msg
            }
            ("pass", [release, path]) if busy => {
                let job = claim.job.as_ref().unwrap();
                if *release != job.release {
                    return Err("Wrong release for this checkout".into());
                }
                let fix = claim.fix.as_ref().ok_or("Missing verification request")?;
                let receipt = self.w.receipt(path, fix, &claim.before, job.at)?;
                if self.snapshot(&claim.before.keys().cloned().collect::<Vec<_>>())? != fix.files {
                    return Err("Checked-out files drifted during verification".into());
                }
                let msg = format!(
                    "{id} has a matching ordinary receipt for {} under {release}. Independent checkoff remains. {path} {}",
                    fix.selector, receipt["sha256"]
                );
                self.state.claims.get_mut(id).unwrap().receipt = Some(receipt);
                msg
            }
            ("release", [why]) if !busy => {
                let result = if claim.receipt.is_some() {
                    "review receipt recorded"
                } else {
                    "no passing receipt"
                };
                let msg = format!("Released checkout {id} ({result}). {}", note(why)?);
                self.state.claims.remove(id);
                msg
            }
            _ => {
                return Err(
                    "Unsupported arguments or checkout phase. Read issues ID before retrying."
                        .into(),
                );
            }
        };
        let message_id = self.send(self.side.peer(), Some(id), message)?;
        self.commit(id)?;
        Ok(
            json!({"message":message_id,"claim":self.state.claims.get(id),"issue":id,"row_changed":self.state.claims.get(id).is_some_and(|c|self.w.rows.get(id).is_none_or(|s|text_key(s)!=c.row))}),
        )
    }
}
