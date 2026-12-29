//! Source-equivalent PF1 wire fixtures. Pristine observations are cached by role;
//! every changed capture or manifest goes back through the real PF1 reader.
use crate::timing;
use anyhow::{Context, Result};
use serde_json::{Value, json};
use std::cell::OnceCell;

pub(super) struct Fixtures {
    pub manifest: Value,
    pub lines: [Vec<String>; 3],
    observed: [OnceCell<Value>; 3],
    boundary: OnceCell<Vec<String>>,
}

pub(super) fn edit(lines: &mut [String], index: usize, changes: Value) -> Result<()> {
    let line = lines.get_mut(index).context("Missing fixture sample.")?;
    let mut row = crate::strict::parse(line)?;
    for (key, value) in changes.as_object().context("Expected sample edits.")? {
        row[key.as_str()] = value.clone();
    }
    *line = row.to_string();
    Ok(())
}

fn wire(index: usize) -> Vec<String> {
    let role = if index == 0 { "authority" } else { "client" };
    let mut lines = Vec::with_capacity(3603);
    lines.push(json!({"kind":"capture","schemaVersion":1,"runId":11,"sessionId":22,
        "process":index+1,"role":role}).to_string());
    for i in 0..=3600_u64 {
        let stamp = 15_000_000_000_u64 + i * 1_000_000_000 / 60;
        let row = if index == 0 {
            json!({"kind":"tick","sequence":i+1,"elapsedNs":stamp,"tick":900+i,
                "scheduled":900+i,"completed":900+i,"debt":0,"criticalWorkNs":{"value":8000000}})
        } else {
            let input = if matches!(i, 100 | 200) { json!({"value":55000000}) }
                else { json!({"unavailable":"notSampled"}) };
            json!({"kind":"frame","sequence":i+1,"elapsedNs":stamp,"frame":900+i,
                "epoch":1,"confirmedTick":900+i,"appIntervalNs":{"value":16666666},
                "cpuTimeNs":{"value":6000000},"inputSampleNs":{"unavailable":"notSampled"},
                "gpuTimeNs":{"unavailable":"unsupported"},"presentIntervalNs":{"value":16666666},
                "inputToVisibleNs":input,"renderExtent":{"value":[1280,720]},
                "outputExtent":{"value":[1280,720]},"qualityProfile":{"value":2},
                "displayMillihz":{"value":60000}})
        };
        lines.push(row.to_string());
    }
    lines.push(json!({"kind":"end","attempted":3601,"written":3601,"droppedRecords":0}).to_string());
    lines
}

impl Fixtures {
    pub fn new() -> Self {
        let manifest = json!({
            "schemaVersion":1,"runId":11,"sessionId":22,"scope":"windows-live","clientProfile":"minimum",
            "authority":{"path":"server","process":1,"startNs":15_000_000_000_u64},
            "clients":[
                {"path":"A","process":2,"startNs":15_000_000_000_u64,"epoch":1,"qualityProfile":2,"inputSamples":2},
                {"path":"B","process":3,"startNs":15_000_000_000_u64,"epoch":1,"qualityProfile":2,"inputSamples":2}
            ],
            "evidence":{"gatesFrozen":true,"workloadVerified":true,"artifactsMatched":true,
                "functionalRecoveryPassed":true,"timingIsolationVerified":true,
                "presentationVerified":true,"inputToVisibleVerified":true}
        });
        Self { manifest, lines:std::array::from_fn(wire), observed:Default::default(), boundary:OnceCell::new() }
    }

    pub fn deadlines(&self) -> Result<&Vec<String>> {
        if self.boundary.get().is_none() {
            let mut lines = self.lines[2].clone();
            for index in 2..=3601 {
                let ns = if index <= 37 { 33333334 } else { 16500000 };
                edit(&mut lines, index, json!({"presentIntervalNs":{"value":ns}}))?;
            }
            self.boundary.set(lines).map_err(|_| anyhow::anyhow!("Duplicate deadline fixture."))?;
        }
        self.boundary.get().context("Missing deadline fixture.")
    }

    pub fn observe(&self, manifest: &Value, index: usize, changed: Option<&[String]>) -> Value {
        if let Some(lines) = changed {
            return timing::prepare(manifest, index, &lines.join("\n"));
        }
        if manifest != &self.manifest {
            return timing::prepare(manifest, index, &self.lines[index].join("\n"));
        }
        self.observed[index].get_or_init(|| timing::prepare(
            &self.manifest, index, &self.lines[index].join("\n")
        )).clone()
    }
}
