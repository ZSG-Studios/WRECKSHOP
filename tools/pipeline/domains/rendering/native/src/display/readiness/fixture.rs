use super::super::recipient::Process;
use anyhow::{Context, Result, ensure};
use serde_json::{Value, json};
use std::{fs::{self, OpenOptions}, io::Write, path::{Path, PathBuf}, sync::Arc};

pub(super) struct Fixture {
    pub root: PathBuf,
    pub mode: &'static str,
    pub phases: Vec<Value>,
    pub children: Vec<Arc<Process>>,
    pub active: Vec<Arc<Process>>,
    rows: Vec<Value>,
    tail: Vec<u8>,
}

fn wire(rows: &[Value]) -> Result<Vec<u8>> {
    let mut bytes = Vec::new();
    for row in rows {
        serde_json::to_writer(&mut bytes, row)?;
        bytes.push(b'\n');
    }
    Ok(bytes)
}

impl Fixture {
    pub fn new(id: &str, work: &Path) -> Result<Self> {
        let root = work.join("readiness");
        fs::create_dir(&root)?;
        let mut children = vec![Arc::new(Process {
            role:"Host", identity:100, attempt:1, epoch:0,
            log:"host.log".into(), trace:"host.jsonl".into(),
        })];
        let mut phases = Vec::new();
        let mut rows = vec![
            json!({"kind":"authorityCapture","runId":9,"sessionId":9,"schemaVersion":1,"process":100}),
            json!({"kind":"laneCommit","sequence":1,"tick":1300,"snapshotStatus":"observed","snapshot":{"bodyId":17}}),
        ];
        for (role, epoch, tick, seq, x, owner, contacts, signal) in [
            ("A",1_i64,4010,2,-100,None,0,"a-baseline"),
            ("B",2_i64,4755,4,100,Some(71),1,"b-first-join"),
        ] {
            let process = 100 + epoch;
            let log = format!("{role}.log");
            let trace = format!("{role}.jsonl");
            let header = json!({"kind":"capture","role":"client","schemaVersion":1,
                "runId":9,"sessionId":9,"process":process});
            fs::write(root.join(&trace), format!("{header}\n"))?;
            fs::write(root.join(&log), format!(
                "initializing\nclient_observation local_us=123 epoch={epoch} tick={tick} body_id=17 position_mm=[{x}, 0, 0] owner={owner:?} revision={contacts} contacts={contacts} baseline=true\n"
            ))?;
            phases.push(json!({"signal":signal,"role":role,"attempt":1,"process":process,
                "log":log,"line":2,"tick":tick,"epoch":epoch}));
            children.push(Arc::new(Process { role, identity:process, attempt:1, epoch, log, trace }));
            rows.push(json!({"kind":"admittedPeer","sequence":seq,"tick":tick-5,
                "epoch":epoch,"peer":40+epoch,"player":70+epoch}));
            rows.push(json!({"kind":"publishState","sequence":seq+1,"tick":tick,"epoch":epoch,"peer":40+epoch,
                "state":{"bodyId":17,"positionMm":[x,0,0],"owner":owner,"revision":contacts,"contacts":contacts}}));
        }
        let mut active = children.clone();
        let mut mode = "Full";
        match id {
            "readiness-missing-admission" => {
                rows.remove(4);
                rows[4]["sequence"] = json!(4);
            }
            "readiness-contradictory-publication" => rows[5]["peer"] = json!(99),
            "readiness-duplicate-publication" | "readiness-conflicting-publications" => {
                let mut extra = rows[5].clone();
                extra["sequence"] = json!(6);
                if id == "readiness-conflicting-publications" { extra["peer"] = json!(99); }
                rows.push(extra);
            }
            "readiness-replaced-original" => active[2] = Arc::new((*children[2]).clone()),
            "readiness-wrong-mode" => mode = "GameplayZero",
            _ => {}
        }
        let keep = match id {
            "readiness-delayed-admission" => 4,
            "readiness-partial-publication" | "readiness-watchdog" | "readiness-wake-cutoff"
            | "readiness-malformed-row" | "retry-regressing-clock" | "retry-changed-a" => 5,
            _ => rows.len(),
        };
        let mut initial = wire(&rows[..keep])?;
        let mut tail = wire(&rows[keep..])?;
        if id == "readiness-partial-publication" {
            ensure!(tail.len() > 19, "Missing split publication");
            initial.extend(tail.drain(..19));
        }
        if id == "readiness-malformed-row" { initial.extend_from_slice(b"{\"kind\":\n"); }
        fs::write(root.join("host.jsonl"), initial)?;
        Ok(Self { root, mode, phases, children, active, rows, tail })
    }

    pub fn original(&self, role: &str) -> Result<&Process> {
        let mut matches = self.children.iter().filter(|c| c.role == role && c.attempt == 1);
        let child = matches.next().context("Missing original process")?;
        ensure!(matches.next().is_none(), "Duplicate original process");
        let current = self.active.iter().find(|c| c.role == role).context("Missing active process")?;
        ensure!(Arc::ptr_eq(child, current), "Full original changed");
        Ok(child.as_ref())
    }

    pub fn after_wait(&mut self, id: &str) -> Result<()> {
        let path = self.root.join("host.jsonl");
        if id == "retry-changed-a" {
            self.rows[3]["state"]["bodyId"] = json!(18);
            fs::write(path, wire(&self.rows)?)?;
        } else if id != "readiness-watchdog" {
            OpenOptions::new().append(true).open(path)?.write_all(&self.tail)?;
            self.tail.clear();
        }
        Ok(())
    }
}
