#![allow(dead_code)]
use serde_json::{Value, json};
use std::{
    fs,
    path::PathBuf,
    process::{Command, Output},
    sync::atomic::{AtomicUsize, Ordering},
    time::{SystemTime, UNIX_EPOCH},
};
pub const COD: &str = "codex";
pub const CLA: &str = "claude";
pub const ID: &str = "WS-651";
pub const FILE: &str = "game/fix.rs";
pub const CASE: &str = "build-target/record-link";
pub const QUEUE: &str = "**STAGE ONE RESUMED**\n**RELEASE CHECK-1 (isolated prior release).**\n**USER STOP historical**\n";
pub const REGISTER: &str = "# test\n## Open\n| ID | Finding |\n| WS-651 | Scratch |\n| WS-652 | Other |\n## Closed\n| WS-653 | History |\n";
pub const DIR: &str = ".data/validation/verification/A123-B456";
pub const RES: &str = ".data/validation/verification/A123-B456/result.json";
static SERIAL: AtomicUsize = AtomicUsize::new(0);

pub struct Fixture(pub PathBuf);
impl Fixture {
    pub fn new() -> Self {
        let t = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_millis();
        let root = PathBuf::from(
            std::env::var_os("WS_MAIN_TMP").expect("Run with xmake ws in tools/workflow/main"),
        )
        .join(format!(
            "m-{}-{t}-{}",
            std::process::id(),
            SERIAL.fetch_add(1, Ordering::Relaxed)
        ));
        fs::create_dir(&root).unwrap();
        let f = Self(root);
        // Text fixtures only. No Git repository, worktree, client or game is opened.
        f.put(".git/HEAD", "ref: refs/heads/main\n");
        f.put(".data/team/Sessions.md","## Claude Code sessions (current)\n| WRECKSHOP · MAIN | claude-example |\n## Gone\n| WRECKSHOP · MAIN | gone-example |\n## Codex threads\n| WRECKSHOP · MAIN | codex-example |\n");
        f.put(".data/team/Queue.md", QUEUE);
        f.put("markdowns/issues.md", REGISTER);
        f.put(FILE, "before");
        f
    }
    pub fn put(&self, name: &str, content: &str) {
        let path = self.0.join(name);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(path, content).unwrap();
    }
    pub fn command(&self, side: &str, args: &[&str]) -> Command {
        let mut cmd = Command::new(env!("CARGO_BIN_EXE_wreckshop-main"));
        cmd.arg("--root").arg(&self.0).arg(side).args(args);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x08000000);
        }
        cmd
    }
    pub fn out(&self, side: &str, args: &[&str]) -> Output {
        self.command(side, args).output().unwrap()
    }
    pub fn ok(&self, side: &str, args: &[&str]) -> Value {
        let o = self.out(side, args);
        assert!(
            o.status.success(),
            "{args:?} {}",
            String::from_utf8_lossy(&o.stderr)
        );
        serde_json::from_slice(&o.stdout).unwrap()
    }
    pub fn no(&self, side: &str, args: &[&str], reason: &str) {
        let o = self.out(side, args);
        assert!(
            !o.status.success() && String::from_utf8_lossy(&o.stderr).contains(reason),
            "{args:?}: {o:?}"
        );
    }
    pub fn key(&self, id: &str) -> String {
        self.ok(CLA, &["issues", id])["revision"]
            .as_str()
            .unwrap()
            .into()
    }
    pub fn queue(&self) -> String {
        self.ok(COD, &["status"])["queue"].as_str().unwrap().into()
    }
    pub fn lead(&self) {
        let id = self.ok(COD, &["request", "Authorized local example"])["posted"]
            .as_str()
            .unwrap()
            .to_owned();
        self.ok(
            CLA,
            &[
                "reply",
                &id,
                "released",
                "done",
                "prior operator released",
                "none",
            ],
        );
        let status = self.ok(COD, &["status"]);
        self.ok(
            COD,
            &[
                "accept",
                &id,
                status["reply_key"].as_str().unwrap(),
                status["queue"].as_str().unwrap(),
            ],
        );
    }
    pub fn edit(&self) -> String {
        let token = self.ok(CLA, &["checkout", ID, &self.key(ID), FILE])["claim"]["token"]
            .as_str()
            .unwrap()
            .to_string();
        self.put(FILE, "after");
        self.ok(CLA, &["ready", ID, &token, CASE, "fix submit"]);
        token
    }
    pub fn grant_line(&self, t: &str, release: &str) -> String {
        self.ok(COD, &["link", ID, t, release])["line"]
            .as_str()
            .unwrap()
            .to_owned()
    }
    pub fn take(&self, t: &str) {
        let line = self.grant_line(t, "CHECK-1");
        self.put(
            ".data/team/Queue.md",
            &format!("# Queue\n## MAIN releases\n{line}\n<!-- end MAIN releases -->\n{QUEUE}"),
        );
        self.ok(COD, &["take", ID, t, &self.queue(), "CHECK-1"]);
    }
    pub fn original(&self, t: &str) -> Value {
        let files = self.ok(CLA, &["issues", ID])["claim"]["fix"]["files"].clone();
        let sources: Vec<_> = files
            .as_object()
            .unwrap()
            .iter()
            .filter(|(_, sha)| sha.is_string())
            .map(|(file, sha)| json!({"path":file,"sha256":sha}))
            .collect();
        let secs = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_secs();
        let mut days = secs / 86400;
        let leap = |y: u64| u64::from(y % 4 == 0 && (y % 100 != 0 || y % 400 == 0));
        let mut year = 1970;
        while days >= 365 + leap(year) {
            days -= 365 + leap(year);
            year += 1;
        }
        let mut month = 1;
        for length in [31, 28 + leap(year), 31, 30, 31, 30, 31, 31, 30, 31, 30, 31] {
            if days < length {
                break;
            }
            days -= length;
            month += 1;
        }
        let utc = format!(
            "{year:04}-{month:02}-{:02}T{:02}:{:02}:{:02}Z",
            days + 1,
            secs / 3600 % 24,
            secs / 60 % 60,
            secs % 60
        );
        let mut v = json!({"schema":1,"run":"A123-B456","result":"incomplete","host":"windows","target":"windows","host_arch":"x86_64","target_arch":"x86_64","diagnostic":false,"offline":true,"route":"test-batch","startedUtc":utc,
            "selections":[{"run":"A123-B456","result":"unstarted","suite":"build-target","scope":"case","selection":1,
                "requested":["record-link"],"observed":[],"completed":[],"sources":sources}]});
        self.put(&format!("{DIR}/plan.json"), &v.to_string());
        v["selections"][0]["startedUtc"] = json!(utc);
        v["selections"][0]["finishedUtc"] = json!(utc);
        v["selections"][0]["work"] = json!("1-build-target");
        v["selections"][0]["observed"] = json!(["record-link"]);
        if t == "pass" {
            v["selections"][0]["completed"] = json!(["record-link"]);
        }
        v["selections"][0]["result"] = json!(t);
        self.put(
            &format!("{DIR}/selection-1.json"),
            &v["selections"][0].to_string(),
        );
        v["finishedUtc"] = json!(utc);
        v["result"] = json!(t);
        self.put(RES, &v.to_string());
        v
    }
}
