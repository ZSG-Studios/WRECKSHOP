//! These commands are bound at spawn, never selected by PID or a second process lookup.
//! An unanswered observation cannot be inferred from logs, elapsed time or lack of exit.
use crate::{cancelled, platform::Tree, record};
use std::io;
use std::path::Path;
use std::time::Instant;

pub struct Lifecycle {
    role: &'static str,
    attempt: u8,
    pending: &'static [&'static str],
    delivered: Option<String>,
    lifetime: Option<String>,
}

impl Lifecycle {
    pub fn for_client(mode: &str, dir: &Path, argv: &[String]) -> io::Result<Option<Self>> {
        let (role, attempt, pending): (_, _, &'static [&'static str]) = match mode {
            "live-crash-original" => ("B", 1, &["crash"]),
            "live-crash-second" => ("BClean", 2, &["crash"]),
            "live-overlap" => ("B", 1, &["before-replacement", "after-frame", "before-cleanup"]),
            "live-candidate" => ("Incompatible", 1, &["before-cleanup"]),
            "live-replacement" => ("BClean", 2, &[]),
            _ => return Ok(None),
        };
        if dir.file_name().and_then(|s| s.to_str()) != Some(role)
            || !Tree::is_test_client(Path::new(&argv[0]), role == "Incompatible")
            || argv.get(1).map(String::as_str) != Some("--join")
            || argv.get(2).map(String::as_str) != Some("movement")
        {
            return Err(io::Error::other("expected the original live test client"));
        }
        Ok(Some(Self { role, attempt, pending, delivered: None, lifetime: None }))
    }

    pub fn observe(&mut self, tree: &mut Tree, dir: &Path, capture: &str, deadline: Instant, parent: u32)
        -> io::Result<()>
    {
        let Some((&event, rest)) = self.pending.split_first() else { return Ok(()) };
        let file = dir.join(format!("{event}.request"));
        if !file.try_exists()? { return Ok(()); }
        let meta = file.symlink_metadata()?;
        if !meta.is_file() || meta.len() != 65 {
            return Err(io::Error::other("invalid client observation request"));
        }
        let message = std::fs::read_to_string(file)?;
        let token = message.strip_prefix(capture).and_then(|s| s.strip_prefix(':'))
            .filter(|s| s.len() == 32 && s.bytes().all(|b| b.is_ascii_hexdigit()))
            .ok_or_else(|| io::Error::other("changed client observation request"))?;
        // Re-sample the original handle *after* reading the fresh request.
        // A natural exit is observed by the normal path and never acknowledges a crash.
        if tree.poll()?.is_some() || cancelled(dir, parent) || Instant::now() >= deadline {
            return Ok(());
        }
        let fields = format!(
            r#""schema":1,"event":"{event}","capture":"{capture}","pid":{},"role":"{}","attempt":{},"request":"{token}""#,
            tree.pid(), self.role, self.attempt);
        if event == "crash" {
            tree.simulate_crash()?;
            self.delivered = Some(fields);
        } else {
            record(dir, &format!("{event}.json"), &format!(r#"{{{fields},"exited":false}}"#))?;
        }
        self.pending = rest;
        Ok(())
    }

    pub fn observe_exit(&mut self, tree: &Tree, capture: &str) -> io::Result<()> {
        let (created, exited) = tree.observed_times()?;
        // Retain decimal strings. FILETIME would lose precision as a Lua double.
        self.lifetime = Some(format!(
            concat!(r#","lifetime":{{"schema":1,"pid":{},"capture":"{}","role":"{}","attempt":{},"#,
                    r#""created":"{}","exited":"{}"}}"#),
            tree.pid(), capture, self.role, self.attempt, created, exited));
        Ok(())
    }

    // Only called after original handle exit, final census and log drain.
    pub fn confirmed_exit(self, code: i32) -> String {
        let Some(lifetime) = self.lifetime else { return String::new() };
        match self.delivered {
            Some(fields) if code == Tree::CRASH_CODE => {
                format!(r#"{lifetime},"simulated_crash":{{{fields},"code":{code}}}"#)
            }
            _ => lifetime,
        }
    }
}
