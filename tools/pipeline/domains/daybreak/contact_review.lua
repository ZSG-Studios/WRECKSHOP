-- Independent original-record comparison for native contact projection and
-- actual validated guest response. No selection, live witness or API refusal
-- is created here. The CLI-owning caller supplies the independent document.
local function keys(data,value,names,label)
    assert(data.is_object(value),"missing "..label)
    local expected={};for key in names:gmatch("%S+") do expected[key]=true;assert(value[key]~=nil,"missing "..label.." "..key) end
    for key in pairs(value) do assert(expected[key],"unexpected "..label.." field") end
end
local function same(data,a,b)
    if a==b then return end
    assert((data.is_object(a) and data.is_object(b)) or (data.is_array(a) and data.is_array(b)),
        "independent contact original value differs")
    for key,value in pairs(a) do same(data,value,b[key]) end
    for key in pairs(b) do assert(a[key]~=nil,"extra independent contact original field") end
end
local function copy(row) local out={};for k,v in pairs(row) do out[k]=v end;return out end
local function file_key(file) return path.absolute(file):gsub("\\","/"):lower() end

-- ReadReview={Path,Sha256}. Denied/Restored.Record are full independently
-- supplied original composite records, not expected flags or claimed passes.
function verify(ctx,review,contact,directory,src,data,dir)
    assert(not ctx.cancelled() and data.is_object(contact) and contact.Mode=="ContactDenial" and
        contact.Scope=="windows-live-contact-denial" and contact.Status=="public-observations-only" and
        type(contact.RunId)=="string" and src.positive(contact.SessionId) and data.is_object(contact.Sources),
        "completed original contact observations required before independent read review")
    keys(data,review,"Path Sha256","independently selected contact read review")
    assert(type(review.Path)=="string" and src.pin(review.Sha256),"independent contact read review pin missing")
    local root=path.absolute(directory,ctx.root);local review_file=path.absolute(review.Path,ctx.root)
    local ids=import("identity",{rootdir=path.join(dir,"session"),anonymous=true})
    local review_raw,review_pin=src.read(review_file,review.Sha256,false,8388608)
    local envelope=data.decode(review_raw,"independent original contact read review")
    keys(data,envelope,"SchemaVersion Kind Mode Semantics RunId Run SessionId HostProcess AnchorTick BodyId Sources Denied Restored",
        "independent contact read envelope")
    keys(data,envelope.Sources,"ReadEvidenceSha256 SetupSha256 CueCoverageSha256","independent contact source pins")
    assert(envelope.SchemaVersion==1 and envelope.Kind=="independent-native-contact-read-review" and envelope.Mode=="ContactDenial" and
        envelope.Semantics=="native game projection for guest plus actual guest response; no guest-invoked API claim" and
        envelope.RunId==contact.RunId and envelope.SessionId==contact.SessionId and
        data.is_object(contact.Plan) and envelope.AnchorTick==contact.Plan.AnchorTick,
        "independent contact review is not this original encounter")
    for _,key in ipairs({"ReadEvidenceSha256","SetupSha256","CueCoverageSha256"}) do
        assert(src.pin(contact.Sources[key]) and envelope.Sources[key]==contact.Sources[key],"independent contact source pin differs")
    end
    local originals={}
    local function bytes(file,pin,limit)
        assert(not ctx.cancelled() and type(file)=="string" and path.is_absolute(file) and src.pin(pin) and
            file_key(file)~=file_key(review_file) and pin~=review_pin,
            "read review cannot be one of the original artifacts it judges")
        local raw,actual=src.read(file,pin,false,limit or 67108864)
        assert(not originals[file] or originals[file]==actual,"original contact source pin changed")
        originals[file]=actual;return raw,actual
    end
    local function document(file,pin,limit)
        local raw=bytes(file,pin,limit);local result=data.decode(raw,file)
        assert(data.is_object(result),"original contact document missing")
        return result
    end
    local function fixed(ref,leaf,pin)
        keys(data,ref,"Path Sha256","original contact artifact reference")
        assert(ref.Path==path.join(root,leaf) and ref.Sha256==pin and src.pin(pin),"different original contact artifact")
        return ref
    end
    assert(src.pin(contact.Sources.LauncherSha256) and src.pin(contact.Sources.PendingSha256),"original contact collection pins missing")
    local launcher=document(path.join(root,"launcher.json"),contact.Sources.LauncherSha256)
    assert(launcher.mode=="ContactDenial" and launcher.scope=="windows-live-contact-denial" and launcher.runId==contact.RunId and
        launcher.sessionId==contact.SessionId and launcher.subject=="experiences/movement/multiplayer" and
        launcher.result=="pass" and launcher.released==true and data.is_object(launcher.contactSources),
        "original contact launcher differs")
    local read_ref=fixed(launcher.contactSources.reads,"contact-read-evidence.json",contact.Sources.ReadEvidenceSha256)
    local cue_ref=fixed(launcher.contactSources.cues,"contact-cue-coverage.json",contact.Sources.CueCoverageSha256)
    local pending_ref=fixed(launcher.contactSources.pending,"contact-closed-pending.json",contact.Sources.PendingSha256)
    local evidence=document(read_ref.Path,read_ref.Sha256)
    local cue=document(cue_ref.Path,cue_ref.Sha256)
    local pending=document(pending_ref.Path,pending_ref.Sha256)
    local selection,anchor=assert(pending.Selection),assert(pending.Anchor)
    assert(pending.OriginalDirectory==root and selection.Mode=="ContactDenial" and selection.RunId==contact.RunId and
        selection.Session==contact.SessionId and selection.Run==envelope.Run and selection.HostProcess==envelope.HostProcess and
        anchor.AnchorTick==envelope.AnchorTick and evidence.Kind=="original-native-contact-projection-evidence" and
        evidence.SchemaVersion==1 and evidence.Semantics==envelope.Semantics and cue.Complete==true,
        "original contact selection/read/cue identity differs")
    for _,key in ipairs({"RunId","Run","HostProcess","AnchorTick","BodyId"}) do
        assert(envelope[key]==evidence[key] and evidence[key]==cue[key],"independent encounter identity differs")
    end
    assert(evidence.Session==contact.SessionId and cue.Session==contact.SessionId and
        evidence.HostObservationRef==anchor.HostObservationRef and cue.HostObservationRef==anchor.HostObservationRef and
        evidence.DeniedBeginRef==cue.DeniedBeginRef and evidence.RestoredBeginRef==cue.RestoredBeginRef,
        "contact read evidence belongs to different physical begins")
    assert(data.is_object(contact.Physical) and type(contact.Physical.Authority)=="table" and #contact.Physical.Authority==52,
        "normalized original contact physical episode missing")
    local physical_begins={};local body=ids.decimal(evidence.BodyId)
    for _,row in ipairs(contact.Physical.Authority) do
        assert(row.BodyId==body,"normalized original contact body differs from reviewed native reads")
        if row.Edge=="begin" then assert(not physical_begins[row.Tick],"duplicate original physical begin");physical_begins[row.Tick]=row.EdgeRef end
    end
    assert(physical_begins[anchor.AnchorTick+63]==evidence.DeniedBeginRef and
        physical_begins[anchor.AnchorTick+102]==evidence.RestoredBeginRef,"reviewed reads differ from normalized original physical begins")
    local null=import("core.base.json",{anonymous=true}).purenull
    assert(cue.DeniedReadRef==null and cue.RestoredReadRef==null,"cue coverage cannot supply its own read verdict")
    -- Reopen the actual original setup selected in the pinned stage, rather
    -- than interpreting a reference string as review independence.
    assert(type(launcher.contactStageRun)=="string" and src.pin(launcher.pinsSha256),"original reviewed contact stage missing")
    local stage=src.basename(path.join(ctx.root,".data/testing/experiences/movement/multiplayer"),launcher.contactStageRun)
    local pins=document(path.join(stage,"live.pins.json"),launcher.pinsSha256)
    assert(pins.ContactDenialSetupSha256==contact.Sources.SetupSha256 and type(pins.ContactDenialSetupFile)=="string",
        "independent review names a different original setup")
    local setup_file=path.absolute(pins.ContactDenialSetupFile,ctx.root)
    local setup=document(setup_file,contact.Sources.SetupSha256,65536)
    assert(setup.SchemaVersion==1 and setup.Kind=="ReviewedOriginalGameSetup" and setup.VectorSha256==selection.VectorSha256 and
        setup.SourceSha256==contact.Sources.SourceSha256 and setup.HookSha256==pins.HookSha256 and
        setup.PlayerA==selection.PlayerA and setup.PlayerB==selection.PlayerB,
        "native contact read actors differ from original reviewed provisioning")
    for _,key in ipairs({"StartupRef","OwnerReleaseRef","SlotReviewRef"}) do assert(setup[key]==selection[key],"original contact setup reference differs") end
    local documents={};local publications={}
    for i,which in ipairs({"Denied","Restored"}) do
        local leaf=i==1 and "contact-denied-read.json" or "contact-restored-read.json"
        local ref=evidence[which]
        keys(data,ref,"Path Sha256","original contact read composite reference")
        assert(ref.Path==path.join(root,leaf) and src.pin(ref.Sha256),"different original read composite path")
        local actual=document(ref.Path,ref.Sha256)
        local supplied=envelope[which]
        keys(data,supplied,"Path Sha256 Record","independently supplied original contact composite")
        assert(supplied.Path==ref.Path and supplied.Sha256==ref.Sha256,"independent original composite pin differs")
        same(data,supplied.Record,actual)
        documents[leaf]=actual;publications[leaf]=ref
        assert(evidence[which.."ReadRef"]==ref.Path.."@"..ref.Sha256,"contact read result reference differs from actual composite")
    end
    assert(publications["contact-denied-read.json"].Path~=publications["contact-restored-read.json"].Path and
        publications["contact-denied-read.json"].Sha256~=publications["contact-restored-read.json"].Sha256,
        "denied and restored observations alias an original result")
    documents["contact-read-evidence.json"]=evidence;publications["contact-read-evidence.json"]=read_ref
    -- Reconstruct only already decoded original records and source row locators.
    -- The comparison-only publisher below never writes or creates a live fact.
    local daybreak=launcher.daybreakEvidence
    assert(data.is_object(daybreak) and daybreak.path=="daybreak-collection.json" and src.pin(daybreak.sha256),"original Daybreak collection pin missing")
    local retained=document(path.join(root,daybreak.path),daybreak.sha256)
    assert(retained.mode=="ContactDenial" and retained.runId==selection.RunId and retained.sessionId==selection.Session and
        data.is_object(retained.records),"different retained native contact sources")
    local host=copy(assert(retained.records.Host));local a=assert(retained.records.A)
    assert(host.role=="Host" and host.identity==selection.HostProcess and host.run==selection.Run and host.session==selection.Session and
        host.directory==path.join(root,"Host") and host.stdout==path.join(root,"Host","stdout.log") and
        host.authority==path.join(root,"Host.trace.jsonl.authority.jsonl") and host.source_file==host.authority and
        host.workerLog==path.join(root,"worker.log") and pending.Authority.Path==host.authority and
        pending.Authority.Sha256==host.sourceSha256 and a.role=="A" and a.identity==pending.A.Registration.Process,
        "contact review source is outside the original acquired Host/client")
    local journal_raw=bytes(host.authority,host.sourceSha256)
    local journal=src.journal(journal_raw,data,selection.Session,host.identity,true,selection.Run)
    local lines=src.lines(journal_raw)
    local admissions={}
    for _,row in ipairs(journal.rows) do
        assert(row.originalRef==nil and row.originalRaw==nil,"reserved metadata in native contact source")
        row.originalRef=host.authority..":"..(row.sequence+1);row.originalRaw=lines[row.sequence+1]

    end
    for epoch,row in pairs(journal.admissions) do
        local key=ids.decimal(epoch);assert(not admissions[key],"ambiguous original contact admission");admissions[key]=row
    end
    host.authority_header,host.authority_end=journal.header,journal.footer
    local actual_obs={data=data,journal=journal.rows,commits=journal.commits,admissions=admissions}
    local scenario,why=import("plan",{rootdir=path.join(dir,"contact"),anonymous=true}).caller(selection,anchor)
    assert(scenario,why);same(data,scenario.Plan,contact.Plan)
    local expected_sources={}
    assert(data.is_array(evidence.Sources) and #evidence.Sources>=3,"original read raw source pins missing")
    for _,ref in ipairs(evidence.Sources) do
        keys(data,ref,"Path Sha256","original contact raw source pin")
        assert(not expected_sources[ref.Path] and src.pin(ref.Sha256),"duplicate original contact raw source")
        assert(type(ref.Path)=="string" and path.is_absolute(ref.Path),"original contact raw source path missing")
        if ref.Path~=host.stdout and ref.Path~=host.authority then
            local leaf=path.filename(ref.Path)
            assert(path.directory(ref.Path)==root and (leaf=="worker.log" or leaf:match("^worker%.log%.incarnation%-[1-9]%d*$")),
                "unrelated raw file in original contact evidence")
        end
        expected_sources[ref.Path]=ref.Sha256;bytes(ref.Path,ref.Sha256)
    end
    assert(expected_sources[host.stdout]==host.stdoutSha256 and expected_sources[host.authority]==host.sourceSha256,
        "original contact source inventory omits Host streams")
    -- All remaining expected sources must be the literal worker log chosen by
    -- its actual native incarnation; no source path is supplied by the review.
    for file in pairs(expected_sources) do
        if file~=host.stdout and file~=host.authority then
            local leaf=path.filename(file)
            assert(path.directory(file)==root and (leaf=="worker.log" or leaf:match("^worker%.log%.incarnation%-[1-9]%d*$")),
                "unrelated raw file in original contact evidence")
        end
    end
    local seen={}
    local function compare_publication(leaf,value)
        assert(not seen[leaf] and documents[leaf] and publications[leaf],"unexpected or repeated contact read result")
        same(data,value,documents[leaf]);seen[leaf]=true
        return publications[leaf]
    end
    local collected=import("contact_reads",{rootdir=os.scriptdir(),anonymous=true}).collect(
        {obs=actual_obs,records={Host=host,A=a},selection=selection,scenario=scenario,anchor=anchor},compare_publication)
    assert(collected==read_ref and seen["contact-denied-read.json"] and seen["contact-restored-read.json"] and seen["contact-read-evidence.json"],
        "original two-result contact evidence was not fully compared")
    for file,pin in pairs(originals) do assert(not ctx.cancelled() and hash.sha256(file):upper()==pin,"original contact review source changed") end
    assert(not ctx.cancelled() and file_key(review_file)~=file_key(read_ref.Path) and
        hash.sha256(review_file):upper()==review_pin,"independent contact read review changed")
    return {Result="pass",RunId=contact.RunId,SessionId=contact.SessionId,EvidenceSha256=review_pin}
end