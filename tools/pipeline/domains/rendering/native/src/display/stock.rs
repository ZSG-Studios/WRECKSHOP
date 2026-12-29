//! Import only the original, unannotated Gameplay fixture. Derive each
//! readiness checkpoint independently before adding the Full display schedule.
use super::{digest, plan};
use crate::strict;
use anyhow::{Context, Result, ensure};
use serde_json::Value;
use std::{fs,path::Path};

static EXPECTED: std::sync::OnceLock<String> = std::sync::OnceLock::new();
pub(crate) fn pin(sha:&str)->Result<()> {
    ensure!(EXPECTED.set(sha.to_owned()).is_ok(),"Reassigned display fixture pin");
    Ok(())
}

pub(super) fn original(work:&Path,anchor:i64)->Result<Value>{
    let root=work.parent().context("No rendering suite directory")?;
    let bytes=fs::read(root.join("display-input.json"))?;
    ensure!(EXPECTED.get()==Some(&digest(&bytes)),"Display fixture bytes changed before admission");
    let data=strict::parse(std::str::from_utf8(&bytes)?)?;
    let original=&data["original"];
    ensure!(original["AnchorTick"]==anchor && original["Scripts"].as_object().is_some_and(|s|s.len()==3),
        "Display anchor or original script inventory differs");
    for (id,role) in [("A:1","A"),("B:1","B"),("B:2","BClean")] {
        let script=&original["Scripts"][id];
        let name=format!("scenario-inputs/{role}.txt");
        let bytes=fs::read(root.join(&name))?;
        ensure!(!bytes.is_empty() && script["Path"]==name && script["Sha256"]==digest(&bytes),
            "Changed original script bytes for {role}");
    }
    let actual=plan::schedule(original,anchor)?;
    ensure!(actual==data["schedule"],"Authored Full display schedule differs");
    Ok(original.clone())
}
