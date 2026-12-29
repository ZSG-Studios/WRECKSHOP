//! Exercise the public four-file route with synthetic sources in this case's work directory.
use super::*;
use std::{fs::File, io::Write};

fn bind(binding:&mut V, work:&Path, name:&str, file:&str, data:&str)->Result<V>{
    let path=work.join(file);
    let source=text(&binding["BoundSources"],&format!("{name}Ref"))?.to_owned();
    // Pin the synthetic writer's bytes before the verifier opens the file.
    let hash=strict::digest(data.as_bytes());
    File::create_new(&path)?.write_all(data.as_bytes())?;
    binding["Sources"][name]=json!({"Path":path.to_str().context("Invalid fixture path")?,"SourceRef":source});
    binding["Witness"]["SourceDigests"][name]=json!(hash);
    Ok(json!({"SourceRef":source,"Sha256":hash}))
}

fn refuse(binding:&V, reason:&str)->Result<()>{
    let error=capture::public(binding).err().context("H11 accepted contradictory public evidence")?;
    ensure!(error.to_string()==reason,"Expected {reason}, observed {error:#}");
    Ok(())
}

pub(super) fn controls(f:&Fixture, work:&Path)->Result<V>{
    let mut binding=json!({"Control":f.control,"SolveContexts":f.contexts,
        "Witness":f.witness,"BoundSources":f.scope,"Sources":{}});
    for owner in ["Witness","BoundSources"] {
        binding[owner]["AuthorityRef"]=json!("synthetic-authority-source");
    }
    let mut receipts=json!({});
    for (name,file,data) in [
        ("Update","updates.jsonl",f.original()),("Authority","authority.jsonl",wire(&f.authority)),
        ("Client","client.jsonl",wire(&f.client)),("Extraction","extraction.log",f.log.clone())
    ] {
        receipts[name]=bind(&mut binding,work,name,file,&data)?;
    }
    let report=capture::public(&binding)?;
    ensure!(
        report["Scope"] == "h11-hold-and-recovery"
            && report["AlignedTick"] == 60
            && report["AlignedOpenElapsedNs"] == 1_000_000_000_u64,
        "Synthetic H11 window boundaries differ"
    );
    let error = crate::physics::public(&binding)
        .err()
        .context("Live H11 accepted the synthetic one-second Open fence")?;
    ensure!(
        error.to_string() == "H11 hold is not at the authored Open +30-second fence",
        "Unexpected live H11 fence refusal: {error:#}"
    );
    ensure!(report["SourceReceipts"]==receipts,"H11 four-source receipts differ");
    for name in ["Update","Authority","Client","Extraction"] {
        let mut bad=binding.clone();
        bad["Witness"]["SourceDigests"][name]=json!(strict::digest(b"changed"));
        refuse(&bad,&format!("H11 {name} source digest mismatch"))?;
        for owner in ["Witness","BoundSources"] {
            let mut bad=binding.clone();
            bad[owner][format!("{name}Ref")]=json!("foreign");
            refuse(&bad,&format!("Missing or inconsistent H11 {name} source binding"))?;
        }
    }

    // The confirmation can remain visible on 77 if applied before 76 closed.
    let mut earlier=binding.clone();
    let mut client=f.client.clone();
    client[1]["frame"]=json!(76);
    client.insert(2,json!({"kind":"frame","frame":76,"sequence":2,"epoch":1,
        "confirmedTick":59,"elapsedNs":5,"h11Qpc":715}));
    client[3]["sequence"]=json!(3);
    client[4]=footer(3);
    earlier["Witness"]["FrameSequence"]=json!(3);
    bind(&mut earlier,work,"Client","carried-confirmation.jsonl",&wire(&client))?;
    let carried=capture::public(&earlier)?;
    ensure!(carried["Occurrence"]==report["Occurrence"],"Earlier confirmation changed occurrence boundaries");

    // A second applied observation in the same Update supersedes the first.
    let mut multiple=earlier.clone();
    let mut batch=client.clone();
    batch.insert(1,json!({"kind":"link","phase":"clientConfirmed","frame":76,"sequence":1,
        "epoch":1,"tick":58,"elapsedNs":4,"h11Qpc":705}));
    for (i,row) in batch[2..=4].iter_mut().enumerate() {row["sequence"]=json!(i+2);}
    batch[5]=footer(4);
    multiple["Witness"]["ConfirmationSequence"]=json!(2);
    multiple["Witness"]["FrameSequence"]=json!(4);
    bind(&mut multiple,work,"Client","multiple-confirmations.jsonl",&wire(&batch))?;
    let applied=capture::public(&multiple)?;
    ensure!(applied["Occurrence"]==report["Occurrence"],"Last applied confirmation was not retained");

    let mut absent=binding.clone();
    let mut missing=f.client.clone();
    missing[1]["frame"]=json!(76);
    bind(&mut absent,work,"Client","missing-closure.jsonl",&wire(&missing))?;
    refuse(&absent,"Missing closed confirmation frame")?;
    for (file,key,value,reason) in [
        ("wrong-tick.jsonl","confirmedTick",58,"Carried confirmation identity differs"),
        ("wrong-epoch.jsonl","epoch",2,"Carried confirmation identity differs"),
        ("early-closure.jsonl","h11Qpc",709,"Carried confirmation QPC order differs"),
        ("late-closure.jsonl","h11Qpc",801,"Carried confirmation QPC order differs"),
    ] {
        let mut bad=earlier.clone();
        let mut altered=client.clone();
        altered[2][key]=json!(value);
        bind(&mut bad,work,"Client",file,&wire(&altered))?;
        refuse(&bad,reason)?;
    }

    // Valid pins must not disguise a late confirmation or a shadowed queue status.
    let mut bad=earlier;
    client.remove(2);
    client.insert(1,json!({"kind":"frame","frame":76,"sequence":1,"epoch":1,
        "confirmedTick":58,"elapsedNs":4,"h11Qpc":705}));
    client[2]["sequence"]=json!(2);
    bad["Witness"]["ConfirmationSequence"]=json!(2);
    bind(&mut bad,work,"Client","late-confirmation.jsonl",&wire(&client))?;
    refuse(&bad,"Confirmation follows its closed PF1 frame")?;

    let log=f.log.replace("owner=None","owner=None pf1_status=dropped");
    bind(&mut binding,work,"Extraction","contradictory.log",&log)?;
    refuse(&binding,"Unmatched native extraction: expected one pf1_status= field")?;
    Ok(report)
}
