use crate::workspace::{Workspace, issue_id};
use std::collections::BTreeSet;

const BEGIN: &str = "## MAIN releases";
const END: &str = "<!-- end MAIN releases -->";

fn word(value: &str, limit: usize) -> bool {
    value.len() <= limit
        && value.bytes().any(|b| b.is_ascii_alphanumeric())
        && value
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b"-_.".contains(&b))
}

pub(crate) fn selectors(s: &str) -> bool {
    if s.len() > 4096 {
        return false;
    }
    let mut seen = BTreeSet::new();
    s.split('+').all(|selection| {
        selection
            .split_once('/')
            .is_some_and(|(suite, case)| word(suite, 128) && word(case, 128))
            && seen.insert(selection)
    })
}

impl Workspace {
    // This joins a checkout to a review record. It never authorizes a command.
    pub fn matching_grant(
        &self,
        request: &str,
        release: &str,
        id: &str,
        token: &str,
        selector: &str,
        binding: &str,
    ) -> bool {
        if self.stopped() || !word(request, 128) {
            return false;
        }
        let mut issues = BTreeSet::new();
        let mut tokens = BTreeSet::new();
        let mut active = false;
        let mut ended = false;
        let mut matched = false;
        for line in self.queue.lines() {
            let heading = line.trim_start_matches(['#', ' ', '*', '\u{feff}', '\t']);
            let upper = heading.to_ascii_uppercase();
            if [
                "STAGE ONE RESUMED",
                "USER RESUME",
                "RESUMED",
                "USER STOP",
                "STOP ALL WORK",
            ]
            .iter()
            .any(|s| upper.starts_with(*s))
            {
                break;
            }
            if line == BEGIN {
                if active || ended {
                    return false;
                }
                active = true;
                continue;
            }
            if line == END {
                if !active {
                    return false;
                }
                active = false;
                ended = true;
                continue;
            }
            if !active {
                // A current withdrawal wins even if the row was left in place.
                // Older named RELEASE prose never establishes a match.
                let mut fields = heading.trim_start_matches("- ").split_ascii_whitespace();
                if matches!(
                    fields.next().map(str::to_ascii_uppercase).as_deref(),
                    Some("REVOKED" | "WITHDRAWN" | "HOLD" | "CANCELLED" | "COMPLETED" | "PLANNED")
                ) && fields
                    .next()
                    .is_some_and(|s| s.trim_end_matches(['*', ':', ',']) == release)
                {
                    return false;
                }
                continue;
            }

            // Literal single spaces, no trailing status, comments or extra fields.
            let Some(row) = line.strip_prefix("- RELEASE ") else {
                return false;
            };
            let fields: Vec<_> = row.split(' ').collect();
            let [batch, issue, checkout, case, hash, handoff] = fields[..] else {
                return false;
            };
            if !word(batch, 96)
                || !issue_id(issue)
                || !self.rows.contains_key(issue)
                || !word(checkout, 256)
                || !selectors(case)
                || hash.len() != 64
                || !hash
                    .bytes()
                    .all(|b| b.is_ascii_digit() || (b'A'..=b'F').contains(&b))
                || handoff != request
                || !issues.insert(issue)
                || !tokens.insert(checkout)
            {
                return false;
            }
            // Keep reading after a hit. A later duplicate invalidates the section.
            matched |=
                (batch, issue, checkout, case, hash) == (release, id, token, selector, binding);
        }
        ended && matched
    }
}
