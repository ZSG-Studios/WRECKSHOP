use crate::{
    Result,
    desk::{Desk, Fix, Job, note},
    grant::selectors,
    workspace::{now, text_key},
};
use serde_json::{Value, json};

fn receipt_id(value: &str) -> Result<String> {
    let uuid = value.len() == 36 && value.bytes().enumerate().all(|(index, byte)| {
        if matches!(index, 8 | 13 | 18 | 23) {
            byte == b'-'
        } else {
            byte.is_ascii_hexdigit()
        }
    });
    if uuid || (value.len() == 64 && value.bytes().all(|byte| byte.is_ascii_hexdigit())) {
        return Ok(value.to_owned());
    }
    Err("Expected a receipt UUID or a full SHA-256".into())
}

impl Desk {
    fn repair_pointer(&self, id: &str, file: &str, value: &str) -> Result<String> {
        if !self.w.has_issue_folders() {
            // Workspace admits this path only for the legacy synthetic fixtures.
            return note(value);
        }
        if !self.w.tracked(id) {
            return Err("Expected a tracked issue folder".into());
        }
        let expected = format!("markdowns/issues/{id}/{file}");
        if value != expected || self.w.source(&expected)?.is_none() {
            return Err(format!("Expected the existing canonical issue pointer {expected}"));
        }
        Ok(expected)
    }

    fn repair_build_receipt(&self, id: &str, value: &str) -> Result<String> {
        if self.w.tracked(id) {
            receipt_id(value)
        } else {
            self.repair_pointer(id, "repair.md", value)
        }
    }

    fn ready_reference(&self, id: &str, row: &str, fix: &Fix) -> Result<()> {
        self.repair_pointer(id, "repair.md", &fix.summary)?;
        if self.w.tracked(id) && fix.issue_revision.as_deref() != Some(row) {
            return Err("Submit the fix for the current issue folder revision".into());
        }
        if let Some(value) = &fix.build {
            self.repair_build_receipt(id, value)?;
        }
        Ok(())
    }

    fn issue_review_current(&self, id: &str, fix: Option<&Fix>) -> bool {
        fix.and_then(|fix| fix.issue_revision.as_deref())
            .is_some_and(|reviewed| self.w.rows.get(id).is_some_and(|row| text_key(row) == reviewed))
    }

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
            let valid_reference = self.ready_reference(id, &c.row, f).is_ok();
            let reason = if self.w.rows.get(id).is_none_or(|s| text_key(s) != c.row) {
                Some("issue changed")
            } else if !valid_reference {
                Some("ready reference requires resubmission")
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
            ready.push(json!({"id":id,"token":c.token,"owner":c.owner,"selector":f.selector,
                "binding":f.binding(),"review":reason,"files":f.files,
                "summary":valid_reference.then_some(&f.summary),
                "build":if valid_reference { f.build.as_ref() } else { None }}));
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
        self.ready_reference(id, &c.row, fix)?;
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
        let canonical = self.w.tracked(id);
        if self.w.has_issue_folders() && !canonical {
            return Err("Expected a tracked issue folder".into());
        }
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
        let mut relinquished_receipt = None;
        let message = match (cmd, rest) {
            ("refresh", [revision]) => {
                if *revision != self.w.revision(id)? {
                    return Err("Check the current issue and queue revision".into());
                }
                let row = text_key(&self.w.rows[id]);
                let changed = row != claim.row;
                if canonical && changed && busy {
                    return Err("Finish the active verification before refreshing a changed issue folder".into());
                }
                let reference = if canonical {
                    self.repair_pointer(id, "README.md", &format!("markdowns/issues/{id}/README.md"))?
                } else {
                    format!("Reviewed {id} against the updated register, retaining prior evidence")
                };
                let stale_receipt = canonical && !self.issue_review_current(id, claim.fix.as_ref());
                let c = self.state.claims.get_mut(id).unwrap();
                if canonical && changed && c.job.is_none() && c.receipt.is_none() {
                    c.fix = None;
                }
                if stale_receipt && let Some(receipt) = &mut c.receipt {
                    receipt["requires_issue_rereview"] = json!(true);
                }
                c.row = row;
                reference
            }
            ("ready", [case, summary, build @ ..])
                if !busy && claim.receipt.is_none() && build.len() <= 1 =>
            {
                if !selectors(case) {
                    return Err("Expected distinct suite/case selectors joined by + (at most 4096 bytes)".into());
                }
                let files = self.snapshot(&claim.before.keys().cloned().collect::<Vec<_>>())?;
                let summary = self.repair_pointer(id, "repair.md", summary)?;
                let build = build.first().map(|s| self.repair_build_receipt(id, s)).transpose()?;
                let fix = Fix {
                    files,
                    selector: case.clone(),
                    summary: summary.clone(),
                    build,
                    issue_revision: canonical.then(|| claim.row.clone()),
                };
                let reference = if canonical {
                    summary
                } else {
                    format!("sha256:{}", fix.binding())
                };
                self.state.claims.get_mut(id).unwrap().fix = Some(fix);
                reference
            }
            ("take", [queue, release]) if claim.job.is_none() => {
                let fix = claim
                    .fix
                    .as_ref()
                    .ok_or("Owner must mark the fix ready first")?;
                self.ready_reference(id, &claim.row, fix)?;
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
                let msg = if canonical {
                    fix.summary.clone()
                } else {
                    format!("release:{release}")
                };
                let c = self.state.claims.get_mut(id).unwrap();
                c.attempted.push(release.clone());
                c.job = Some(Job {
                    release: release.clone(),
                    queue: queue.clone(),
                    at: now(),
                });
                msg
            }
            ("fail", [release, reference, receipt @ ..]) if busy && receipt.len() <= 1 => {
                if *release != claim.job.as_ref().unwrap().release {
                    return Err("Wrong release for this checkout".into());
                }
                let reference = self.repair_pointer(id, "verification.md", reference)?;
                let receipt = receipt.first().map(|value| receipt_id(value)).transpose()?;
                let msg = if canonical {
                    match receipt {
                        Some(value) if value.len() == 64 => format!("sha256:{value}"),
                        Some(value) => format!(".data/validation/verification/{value}/result.json"),
                        None => reference,
                    }
                } else {
                    let mut message = format!("Returned {id} to its repair owner after {release}. {reference}");
                    if let Some(value) = receipt {
                        message.push_str(&format!(" {value}"));
                    }
                    message
                };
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
                if !selectors(&fix.selector) {
                    return Err("Invalid selector in verification request".into());
                }
                let mut receipt = self.w.receipt(path, fix, &claim.before, job.at)?;
                if self.snapshot(&claim.before.keys().cloned().collect::<Vec<_>>())? != fix.files {
                    return Err("Checked-out files drifted during verification".into());
                }
                if canonical {
                    receipt["reviewed_issue_revision"] = json!(&fix.issue_revision);
                    receipt["requires_issue_rereview"] =
                        json!(!self.issue_review_current(id, Some(fix)));
                }
                self.state.claims.get_mut(id).unwrap().receipt = Some(receipt);
                path.clone()
            }
            ("release", [why, revision @ ..]) if !busy && revision.len() <= 1 => {
                let stale_receipt = claim.receipt.as_ref().filter(|receipt| {
                    canonical && (receipt["requires_issue_rereview"] == true
                        || !self.issue_review_current(id, claim.fix.as_ref()))
                });
                if let [revision] = revision {
                    let receipt = stale_receipt.ok_or("Expected a stale issue receipt to relinquish")?;
                    if *revision != self.w.revision(id)? || text_key(&self.w.rows[id]) != claim.row {
                        return Err("Refresh the checkout with the exact current reviewed revision before relinquishing".into());
                    }
                    relinquished_receipt = Some(receipt.clone());
                } else if stale_receipt.is_some() {
                    return Err("Receipt requires issue re-review before release; the original receipt is retained".into());
                }
                let result = if claim.receipt.is_some() {
                    "review receipt recorded"
                } else {
                    "no passing receipt"
                };
                let reference = self.repair_pointer(id, "review.md", why)?;
                let msg = if canonical { reference } else { format!("Released checkout {id} ({result}). {reference}") };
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
        let mut response = json!({"message":message_id,"claim":self.state.claims.get(id),"issue":id,"row_changed":self.state.claims.get(id).is_some_and(|c|self.w.rows.get(id).is_none_or(|s|text_key(s)!=c.row))});
        if let Some(receipt) = relinquished_receipt {
            response["disposition"] = json!("relinquished_without_verification_credit");
            response["retained_receipt"] = receipt;
        }
        Ok(response)
    }
}
