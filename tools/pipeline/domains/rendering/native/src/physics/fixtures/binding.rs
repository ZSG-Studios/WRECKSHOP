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

fn aligned_public_controls(f: &Fixture, work: &Path, baseline: &V, batch: &[V]) -> Result<()> {
    // Move the existing 60 Hz window from Open +1 s to Open +30 s.
    // Keep the relative work, phase timings and QPC bracket unchanged.
    const TICK_SHIFT: u64 = 1740;
    let mut rows = f.updates.clone();
    let mut previous_start = 0;
    for (index, row) in rows.iter_mut().enumerate() {
        for key in ["due", "committedBefore", "committedAfter", "timelineBefore", "timelineAfter"] {
            row[key] = json!(n(row, key)? + TICK_SHIFT);
        }
        row["driver"]["sampleNs"] = json!(n(&row["driver"], "sampleNs")? + 29_000_000_000);
        for phase in row["fixedPhases"].as_array_mut().context("Missing fixture phases")? {
            for key in ["tick", "timelineTick"] {
                phase[key] = json!(n(phase, key)? + TICK_SHIFT);
            }
        }
        let start = match index {
            0 => 7_000_000_000,
            1 => 7_001_000_000,
            _ => 8_006_000_000 + (index as u64 - 2) * 2_000,
        };
        row["startNs"] = json!(start);
        if index > 0 {
            row["startIntervalNs"] = json!(start - previous_start);
        }
        previous_start = start;
    }

    let mut authority = f.authority.clone();
    for tick in authority.iter_mut().filter(|row| row["kind"] == "tick") {
        for key in ["tick", "completed", "scheduled"] {
            tick[key] = json!(n(tick, key)? + TICK_SHIFT);
        }
    }
    let mut client = batch.to_vec();
    for row in &mut client {
        let key = match row["kind"].as_str() {
            Some("link") => "tick",
            Some("frame") => "confirmedTick",
            _ => continue,
        };
        row[key] = json!(n(row, key)? + TICK_SHIFT);
    }
    let extraction = f.log.replace("confirmed_tick=Some(59)", "confirmed_tick=Some(1799)");
    let observed = format!("client_observation local_us=1 epoch=1 tick=1798 body_id=1 position_mm=[-100, 0, 0] owner=None revision=0 contacts=0 baseline=true\n{extraction}");
    let offer = |epoch: u64, sequence: u64, confirmed: u64, action: &str| format!(
        "client_input local_us=2 epoch={epoch} sequence={sequence} confirmed_tick={confirmed} target_tick={} action={action}",
        confirmed + 6);
    let log = format!("{observed}\n{}", offer(1, 1, 1861, "take"));
    let mut aligned = baseline.clone();
    aligned["Control"]["ConfirmedTick"] = json!(1799);
    aligned["Control"]["ClientExtraction"]["ConfirmedTick"] = json!(1799);
    aligned["Witness"]["ConfirmedTick"] = json!(1799);
    bind(&mut aligned, work, "Authority", "aligned-authority.jsonl", &wire(&authority))?;
    bind(&mut aligned, work, "Client", "aligned-client.jsonl", &wire(&client))?;
    bind(&mut aligned, work, "Extraction", "aligned-extraction.log", &log)?;

    let update_stream = |window: &[V]| {
        let mut original = vec![f.header.clone()];
        original.extend((1..=3).map(|update| json!({"kind":"authorityUpdate","update":update})));
        original.extend_from_slice(window);
        original.push(f.later.clone());
        original.push(footer(original.len() - 1));
        wire(&original)
    };
    bind(&mut aligned, work, "Update", "aligned-updates.jsonl", &update_stream(&rows))?;
    let report = crate::physics::public(&aligned)?;
    ensure!(
        report["AlignedTick"] == 1800
            && report["CommittedAfter"] == 1861
            && report["Owed"] == 60
            && report["FinalDebt"] == 0
            && report["Hold"]["WaitNs"] == 1_002_000_000_u64
            && report["Occurrence"]["FirstStockOffer"]
                == json!({"Line":3,"Epoch":1,"ConfirmedTick":1861,"TargetTick":1867}),
        "Aligned H11 recovery boundaries differ"
    );

    // Recovery commits tick 1861. The positive offers at that exact boundary.
    for (file, first, reason) in [
        ("aligned-no-offer.log", None, "Original H11 A first stock offer is unavailable"),
        ("aligned-early-offer.log", Some(offer(1, 1, 1860, "take")),
            "Original H11 A first stock offer precedes recovery"),
        ("aligned-lost-offer.log", Some(offer(1, 2, 1861, "right")),
            "Original H11 A first input is not the stock Take"),
        ("aligned-foreign-offer.log", Some(offer(2, 1, 1861, "take")),
            "Original H11 A first stock offer identity differs"),
        // A later valid offer cannot replace the early first one.
        ("aligned-repeated-offer.log", Some(format!("{}\n{}", offer(1, 1, 1860, "take"), offer(1, 1, 1861, "take"))),
            "Original H11 A first stock offer precedes recovery"),
    ] {
        let mut changed = aligned.clone();
        let log = first.map_or_else(|| observed.clone(), |first| format!("{observed}\n{first}"));
        bind(&mut changed, work, "Extraction", file, &log)?;
        let error = crate::physics::public(&changed).err()
            .with_context(|| format!("Live H11 accepted {file}"))?;
        ensure!(error.to_string() == reason, "Expected {reason}, observed {error:#}");
    }

    let mut overlap = aligned.clone();
    rows[2]["startNs"] = json!(8_005_000_000_u64);
    rows[2]["startIntervalNs"] = json!(1_004_000_000_u64);
    rows[3]["startIntervalNs"] = json!(1_002_000_u64);
    bind(&mut overlap, work, "Update", "aligned-overlap.jsonl", &update_stream(&rows))?;
    let error = crate::physics::public(&overlap).err().context("Live H11 accepted overlapping updates")?;
    ensure!(error.to_string() == "H11 adjacent update timing unavailable or inconsistent",
        "Unexpected live H11 adjacency refusal: {error:#}");

    aligned["Witness"]["ExtractionLine"] = json!(1);
    bind(&mut aligned, work, "Extraction", "aligned-no-baseline.log", &extraction)?;
    let error = crate::physics::public(&aligned).err().context("Live H11 accepted missing original A baseline")?;
    ensure!(error.to_string() == "Original H11 A baseline before the aligned hold is unavailable",
        "Unexpected live H11 baseline refusal: {error:#}");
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
    for (field, reason) in [
        ("Context", "H11 2D and 3D solve probes use the same context"),
        ("Probe", "H11 2D and 3D solve probes use the same entity"),
    ] {
        let mut duplicate = binding.clone();
        let id = duplicate["SolveContexts"]["2d"][field].clone();
        duplicate["SolveContexts"]["3d"][field] = id;
        refuse(&duplicate, reason)?;
    }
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

    let starts = [
        json!({"startNs": 10, "updateEndOffsetNs": 4}),
        json!({"startNs": 14, "startIntervalNs": 4, "updateEndOffsetNs": 3}),
        json!({"startNs": 19, "startIntervalNs": 5}),
    ];
    adjacent_update_starts(&starts)?;
    for (key, value, reason) in [
        ("startIntervalNs", V::Null, "Expected unsigned integer for startIntervalNs"),
        ("startIntervalNs", json!(5), "H11 adjacent update timing differs"),
        ("updateEndOffsetNs", json!(6), "H11 adjacent update timing differs"),
    ] {
        let mut inconsistent = starts.clone();
        inconsistent[1][key] = value;
        let error = adjacent_update_starts(&inconsistent)
            .err()
            .context("H11 accepted inconsistent adjacent update timing")?;
        ensure!(error.to_string() == reason, "Expected {reason}, observed {error:#}");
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

    let mut with_baseline=multiple.clone();
    with_baseline["Witness"]["ExtractionLine"]=json!(2);
    let log=format!("client_observation local_us=1 epoch=1 tick=58 body_id=1 position_mm=[-100, 0, 0] owner=None revision=0 contacts=0 baseline=true\n{}", f.log);
    bind(&mut with_baseline,work,"Extraction","original-baseline.log",&log)?;
    batch[1]["h11Qpc"]=json!(600);
    bind(&mut with_baseline,work,"Client","pre-hold-baseline.jsonl",&wire(&batch))?;
    ensure!(capture::public(&with_baseline)?["Occurrence"]["OriginalPreHoldBaseline"]==json!({
        "Line":1,"Epoch":1,"Tick":58,"ConfirmationSequence":1,"Qpc":600
    }),"Original pre-hold baseline does not match its first applied link");
    aligned_public_controls(f, work, &with_baseline, &batch)?;
    batch[1]["h11Qpc"]=json!(700);
    bind(&mut with_baseline,work,"Client","baseline-at-hold.jsonl",&wire(&batch))?;
    ensure!(capture::public(&with_baseline)?["Occurrence"]["OriginalPreHoldBaseline"].is_null(),
        "Baseline at hold begin was reported as pre-hold");
    batch[1]["h11Qpc"]=json!(711);
    bind(&mut with_baseline,work,"Client","reversed-confirmations.jsonl",&wire(&batch))?;
    refuse(&with_baseline,"Original H11 confirmation QPC went backwards")?;

    let mut absent=binding.clone();
    let mut missing=f.client.clone();
    missing[1]["frame"]=json!(76);
    bind(&mut absent,work,"Client","missing-closure.jsonl",&wire(&missing))?;
    refuse(&absent,"Missing closed confirmation frame")?;
    for (file,key,value,reason) in [
        ("wrong-tick.jsonl","confirmedTick",58,"Carried confirmation identity differs"),
        ("wrong-epoch.jsonl","epoch",2,"Original H11 client epoch was interrupted"),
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
