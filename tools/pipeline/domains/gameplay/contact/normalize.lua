-- Reopen a completed ContactDenial collection. The launcher pins its own
-- observations. Neither this join nor a physical match is an independent review.
local null=import("core.base.json",{anonymous=true}).purenull
local mode,scope="ContactDenial","windows-live-contact-denial"
local roles={"Host","A","B"}
local stems={Host="host",A="client-a",B="client-b"}

-- One session.identity codec interns the wide numeric atoms across documents.
local function same(data,a,b)
    if a==b then return end
    assert((data.is_object(a) and data.is_object(b)) or (data.is_array(a) and data.is_array(b)),
        "different original contact values")
    for k,v in pairs(a) do same(data,v,b[k]) end
    for k in pairs(b) do assert(a[k]~=nil,"extra contact field "..k) end
end

local function track(s,file,sha)
    assert(s.src.pin(sha) and (not s.files[file] or s.files[file]==sha),"different original contact pin")
    s.files[file]=sha
end

local function document_at(s,file,sha)
    local raw,pin=s.src.read(file,sha,false,67108864)
    track(s,path.absolute(file),pin)
    local value=s.data.decode(raw,file)
    assert(s.data.is_object(value),"expected original contact document")
    return value,pin
end

local function document(s,name,sha)
    return document_at(s,path.join(s.root,name),sha)
end

local function reference(s,ref,name,sha)
    assert(s.data.is_object(ref) and ref.Path==path.join(s.root,name) and
        (not sha or ref.Sha256==sha),"unexpected original contact path or pin")
    track(s,ref.Path,ref.Sha256)
    return ref.Sha256
end

local function publication(s,ref,name)
    return (document(s,name,reference(s,ref,name)))
end

-- A contact run label is independent of its reviewed stage. Only the
-- launcher's retained stage name may select the original manifest and pins.
local function stage(s,ctx)
    local l,src,data=s.launcher,s.src,s.data
    local base=path.join(ctx.root,".data/testing",l.subject)
    local root=src.basename(base,l.contactStageRun)
    local function retained(name,sha)
        local file=path.join(root,name)
        local raw=src.read(file,sha,false,67108864)
        track(s,file,sha)
        return data.decode(raw,name)
    end
    local pins=retained("live.pins.json",l.pinsSha256)
    local manifest=retained("stage/stage.json",l.stageManifestSha256)
    assert(manifest.schema==1 and manifest.subject==l.subject and manifest.run==l.contactStageRun and
        pins.StageManifestSha256==l.stageManifestSha256 and pins.Commit==l.source.before.commit and
        pins.SourceSha256==l.sourceSha256 and pins.ScenarioSha256==l.scenarioSha256 and
        data.is_array(pins.SourceInputs) and #pins.SourceInputs==l.source.before.count and
        type(pins.ContactDenialSetupFile)=="string" and #pins.ContactDenialSetupFile>0 and
        src.pin(pins.ContactDenialSetupSha256) and data.is_object(pins.ContactDenialSetupReview),
        "different reviewed contact stage")
    same(data,pins.ArtifactSha256,l.artifacts)
    local contact=import("contact",s.launch)
    local setupFile=path.absolute(pins.ContactDenialSetupFile,ctx.root)
    local setup,sha=contact.setup(ctx.root,{["scenario-file"]=path.join(s.gameplay.rootdir,"plan/stock.json"),
        ["contact-denial-fixture-sha256"]=l.contact.fixture,["review-input"]=setupFile,
        ["review-input-sha256"]=pins.ContactDenialSetupSha256},pins.SourceSha256,pins.HookSha256,data)
    same(data,setup,pins.ContactDenialSetupReview)
    track(s,setupFile,sha)
    s.setup,s.setupPin=setup,sha
end

-- The exact lead that daybreak/contact_startup.lua writes. An older or altered lead is refused.
function anchored(p,l)
    return p.AnchorTick==l.anchorTick and p.AnchorSourceTick==l.anchorSourceTick and
        p.AnchorLeadTicks==4500 and l.anchorLeadTicks==4500 and p.AnchorTick==p.AnchorSourceTick+4500
end

local function intake(s,ctx,flags,dir)
    local l,r,src,data=s.launcher,s.receipt,s.src,s.data
    for key in pairs(flags) do
        assert(key=="log-directory" or key=="review-input" or key=="review-input-sha256",
            "separate ContactDenial intake required")
    end
    assert((flags["review-input"]~=nil)==(flags["review-input-sha256"]~=nil),
        "expected a paired contact review and digest")
    s.logs=path.absolute(flags["log-directory"],ctx.root)
    assert(path.directory(s.root)==path.join(ctx.root,".data/validation/launch") and
        s.logs==path.join(s.root,"logs") and os.isdir(s.logs) and not os.islink(s.logs) and
        l.logDirectory=="logs" and data.is_object(l.logSha256),"expected original ContactDenial logs")
    s.logSha256=l.logSha256
    assert(l.command=="live-session" and l.schema==1 and l.schemaVersion==1 and l.result=="pass" and
        l.released==true and l.host=="windows" and l.target=="windows" and l.arch=="x86_64" and
        l.mode==mode and r.mode==mode and l.scope==scope and l.collectionScope==scope and
        l.evidenceLayer=="launcher-collection" and r.evidenceLayer==l.evidenceLayer and
        l.subject=="experiences/movement/multiplayer" and r.subject==l.subject and
        type(l.runId)=="string" and l.runId:match("^[%w][%w._%-]*$") and #l.runId<=128 and
        r.run==l.runId and src.positive(l.sessionId) and r.sessionId==l.sessionId and
        r.result=="pass" and r.exitCode==0 and r.error==nil and r.launcher=="launcher.json" and
        r.launcherSha256==s.launcherPin and l.materializedPlan=="materialized-plan.json" and
        r.materializedPlan==l.materializedPlan and src.pin(l.materializedPlanSha256) and
        r.materializedPlanSha256==l.materializedPlanSha256 and not l.d29StartupBinding and
        not l.fullDisplayApplicationPins and not l.trialHandoff,"missing completed original contact session")
    local p=document(s,l.materializedPlan,l.materializedPlanSha256)
    assert(p.SchemaVersion==1 and p.Subject==l.subject and p.Mode==mode and p.Experience=="movement" and
        p.BeforeB=="contact-a-owned" and anchored(p,l) and
        not p.D29Exercise and not p.FullDisplay and data.is_array(p.Scripts) and #p.Scripts==1 and
        data.is_array(p.Steps) and #p.Steps==6,"different contact plan or anchor")
    s.plan=p
    assert(src.pin(l.sourceSha256) and src.pin(l.pinsSha256) and src.pin(l.stageManifestSha256) and
        src.pin(l.scenarioSha256) and l.source.before.sha256==l.sourceSha256 and
        type(l.source.before.commit)=="string" and #l.source.before.commit==40 and
        l.source.before.commit:match("^[0-9a-f]+$") and src.positive(l.source.before.count),
        "missing reviewed contact stage or source pins")
    same(data,l.source.before,l.source.after)
    track(s,path.join(dir,"plan/stock.json"),l.scenarioSha256)
    for _,role in ipairs({"client","server","worker","module"}) do
        assert(src.pin(l.artifacts[role]),"missing reviewed contact artifact")
    end
    stage(s,ctx)
    local ref=l.daybreakEvidence
    assert(ref.path=="daybreak-collection.json" and src.pin(ref.sha256) and
        ref.status=="collection-only; independent-closed-review-required" and
        ref.LifetimeReview==null and ref.SharedScopeReview==null and
        l.LifetimeReview==null and l.SharedScopeReview==null,"missing original contact collection pin")
    local original=document(s,ref.path,ref.sha256)
    assert(original.schemaVersion==1 and original.mode==mode and original.scope==scope and
        original.runId==l.runId and original.sessionId==l.sessionId and original.planSha256==l.materializedPlanSha256 and
        original.status=="original-collection-only; independent-closed-review-required" and
        original.LifetimeReview==null and original.SharedScopeReview==null and data.is_array(l.controls) and
        type(original.controls)=="table","different original contact collection")
    same(data,l.controls,data.array(original.controls))
    same(data,l.contact.closed,original.contact)
    return original
end

local function endpoint(s,row,name,supervisor)
    local data,src=s.data,s.src
    assert(row.directory==name and row.closed==true and row.cleanup_failed==false and
        row.code==0 and row.outer==0 and row.substep=="complete" and src.positive(row.pid) and
        type(row.capture)=="string" and #row.capture==32 and row.capture:match("^%x+$") and
        src.pin(row.runningSha256) and src.pin(row.exitSha256) and src.pin(row.terminal_sha256:upper()),
        "unclosed original contact process")
    local image,imagePin=document(s,name.."/supervisor.json")
    assert(supervisor==name.."/supervisor.json#"..imagePin and image.host=="windows" and image.target=="windows" and
        image.capture==row.capture and image.sha256:upper()==s.launcher.contactClock.imageSha256,
        "different original contact supervisor")
    local start=document(s,name.."/running.json",row.runningSha256)
    local exit=document(s,name.."/exit.json",row.exitSha256)
    local terminal=document(s,name.."/terminal.json",row.terminal_sha256:upper())
    assert(start.schema==1 and exit.schema==1 and terminal.schema==1 and start.pid==row.pid and
        exit.pid==row.pid and terminal.pid==row.pid and start.capture==row.capture and exit.capture==row.capture and
        exit.code==0 and exit.birthId==row.birthId and exit.exitTime==row.exitTime and
        exit.startedAt==row.startedAt and exit.exitedAt==row.exitedAt and row.startedAt<row.exitedAt and
        terminal.code==0 and terminal.accounting_complete==true and terminal.cleanup_failed==false and
        terminal.timed_out==false and terminal.cancelled==false and terminal.held==false and
        data.is_array(terminal.remaining) and #terminal.remaining==0 and not terminal.simulated_crash,
        "different original contact process endpoint")
    local process=import("process",s.launch)
    assert(process.post_stop_job_empty(terminal,row.pid,row.capture),"unconfirmed original contact post-stop job")
    local streams=import("streams",s.launch)
    local closed=streams.tracker(data,row.capture)(terminal.capture_status,row.pid,terminal.elapsed_ms,true)
    same(data,closed,row.streams)
    for _,stream in ipairs(closed) do
        local file=path.join(s.root,name,stream.name..".log")
        assert(os.isfile(file) and not os.islink(file) and os.filesize(file)==stream.bytes,
            "different original contact stream extent")
    end
end

local function observer(s,life)
    local l=s.launcher
    local proof,clock=l.contactClock,life.Clock
    local attempt
    assert(s.data.is_array(l.operations) and proof.directory=="contact-clock" and proof.closed==true,
        "missing closed contact observer")
    for _,row in ipairs(l.operations) do
        if row.directory==proof.directory then
            assert(not attempt and not row.role,"ambiguous contact observer")
            attempt=row
        end
    end
    assert(attempt and attempt.pid==proof.pid and attempt.capture==proof.capture and
        attempt.runningSha256==proof.runningSha256 and attempt.exitSha256==proof.exitSha256 and
        attempt.terminal_sha256==proof.terminalSha256 and attempt.startedAt<s.records.Host.startedAt and
        s.records.Host.exitedAt<attempt.exitedAt and proof.observationRef=="contact-clock/clock-start.json#"..proof.startSha256 and
        proof.domainRef=="Windows/QPC/"..proof.observation and proof.observation:match("^[a-f0-9]+$") and
        #proof.observation==32 and clock.StartRef=="contact-clock/running.json#"..proof.runningSha256 and
        clock.ObservationRef==proof.observationRef and clock.DomainRef==proof.domainRef and
        clock.NativePid==proof.pid and clock.NativeCapture==proof.capture and clock.WindowsInstance==proof.token and
        clock.Frequency==proof.frequency and clock.ImageSha256==proof.imageSha256,
        "different original contact observer identity")
    endpoint(s,attempt,proof.directory,clock.SupervisorRef)
    track(s,path.join(s.root,"wreckshop-launch.exe"),proof.imageSha256)
    local request=path.join(s.root,"contact-clock","terminal.request")
    track(s,request,s.src.digest(proof.capture..":"..proof.observation))
    for _,phase in ipairs({"start","terminal"}) do
        local first=phase=="start"
        local sha=first and proof.startSha256 or proof.endSha256
        assert(s.src.pin(sha),"missing original contact clock endpoint")
        local row=document(s,"contact-clock/clock-"..phase..".json",sha)
        assert(row.schema==1 and row.platform=="Windows" and row.clock=="QPC" and row.phase==phase and
            row.pid==proof.pid and row.capture==proof.capture and row.reservation==proof.reservation and
            row.token==proof.token and row.observation==proof.observation and row.frequency==proof.frequency and
            row.counter==(first and proof.startCounter or proof.endCounter),"different original contact QPC endpoint")
    end
end

local function participants(s,original,pending,closed)
    local l,data=s.launcher,s.data
    local life,pin=document(s,"contact-lifetime-sources.json")
    local ref="contact-lifetime-sources.json#"..pin
    assert(life.SchemaVersion==1 and life.Kind=="original-contact-launcher-source-comparison" and
        life.RunId==l.runId and life.Session==l.sessionId and life.Run==pending.Selection.Run and
        life.CaptureRef==closed.CaptureRef and closed.Lifetime.ReviewRef==ref and
        closed.Lifetime.LauncherRef==ref.."/Participants" and closed.Lifetime.ScopeRef==ref.."/Clock" and
        data.is_array(l.processes) and #l.processes==3,"missing original contact lifetime sources")
    local seen={}
    for i,role in ipairs(roles) do
        local row,stem=l.processes[i],stems[role]
        local who=role=="Host" and role or role..":1"
        local child=life.Participants[who]
        local begin,stop=s.plan.Steps[i],s.plan.Steps[7-i]
        assert(begin.Action=="Start" and begin.Role==role and begin.Attempt==1 and
            stop.Action=="Stop" and stop.Mode=="Clean" and stop.Role==role and
            (role=="A" or (begin.Script==nil and begin.ScriptSha256==nil)) and
            row.role==role and row.attempt==1 and row.exit==0 and row.stop=="Clean" and
            row.stopDiagnostics.capture==row.capture and row.stopDiagnostics.code==0 and
            row.stopDiagnostics.terminalSha256==row.terminal_sha256:upper() and
            row.identity==l.roleIdentities[role] and s.src.positive(row.identity) and not seen[row.identity] and
            row.identity==original.records[role].identity and original.records[role].run==l.sessionId and
            life.StartOrder[i]==who and child.Participant==who and child.Process==row.identity and
            child.NativePid==row.pid and child.NativeCapture==row.capture and child.BirthId==row.birthId and
            child.ExitTime==row.exitTime and child.StartRef==role.."/running.json#"..row.runningSha256 and
            child.ExitRef==role.."/exit.json#"..row.exitSha256 and
            child.TerminalRef==role.."/terminal.json#"..row.terminal_sha256:upper() and
            life.Continuity[role]==child.ExitRef and child.SourceSha256==row.sourceSha256,
            "different original contact role or lifetime")
        assert(child.LauncherRef==nil,"unexpected earlier lifetime reference")
        child.LauncherRef=closed.Lifetime.LauncherRef
        same(data,child,closed.Lifetime.Children[who])
        endpoint(s,row,role,child.SupervisorRef)
        seen[row.identity],s.records[role]=true,row
        for _,stream in ipairs({"stdout","stderr"}) do
            local leaf=stream=="stdout" and stem..".log" or stem..".stderr.log"
            local sha=row[stream.."Sha256"]
            assert(row[stream=="stdout" and "log" or "stderr"]==leaf and l.logSha256[leaf]==sha and
                child.Logs[stream].Sha256==sha,"different original contact stream")
            track(s,path.join(s.root,role,stream..".log"),sha)
        end
        if role=="Host" then
            assert(row.authority=="host.trace.jsonl.authority.jsonl" and row.identity==pending.Selection.HostProcess and
                row.sourceSha256==l.logSha256[row.authority],"different original contact authority")
            reference(s,closed.Authority,"Host.trace.jsonl.authority.jsonl",row.sourceSha256)
            same(data,pending.Authority,closed.Authority)
            local lines=s.src.lines(s.src.read(closed.Authority.Path,row.sourceSha256,false,67108864))
            local stop=data.decode(lines[#lines-1],"contact Host stop")
            assert(stop.kind=="hostStop" and stop.debt==0 and stop.appExitCode==0 and stop.sessionClosed==true and
                stop.endpointStopped==true and stop.workerAtAppExit==true and stop.workerShutdown==true,
                "missing complete contact authority stop")
        else
            local entry=closed[role]
            assert(row.trace==stem..".trace.jsonl" and row.sourceSha256==l.logSha256[row.trace] and
                entry.Registration.Process==row.identity and entry.Presenter==nil and
                row.stopDiagnostics.epoch==entry.Registration.Epoch,"different original contact client")
            reference(s,entry.Log,role.."/stdout.log",row.stdoutSha256)
            reference(s,entry.Capture,role..".trace.jsonl",row.sourceSha256)
            reference(s,pending[role].Terminal,role.."/terminal.json",row.terminal_sha256:upper())
            for _,key in ipairs({"Registration","Log","Capture"}) do same(data,pending[role][key],entry[key]) end
        end
    end
    observer(s,life)
    -- The worker reader owns its retained-file map, including Host/exit.json.
    local workers={launcher=l,receipt=s.receipt,records=s.records,logSha256=s.logSha256,logs=s.logs,data=data,files={}}
    import("session.worker_lifetimes",s.gameplay).verify(workers,s.root,s.src)
    for file,sha in pairs(workers.files) do track(s,file,sha) end
    for leaf,sha in pairs(l.logSha256) do track(s,s.src.basename(s.logs,leaf),sha) end
end

local function originals(s,original)
    local l,data=s.launcher,s.data
    local contact,sources=l.contact,l.contactSources
    local first=publication(s,contact.host,"contact-host-original.json")
    local opening=publication(s,contact.opening,"contact-a-original.json")
    local pending=publication(s,sources.pending,"contact-closed-pending.json")
    local closed=publication(s,contact.closed,"contact-closed-original.json")
    local sel,anchor=first.Selection,first.Anchor
    assert(pending.Status=="pending-independent-closure-review" and pending.OriginalDirectory==s.root and
        pending.CaptureRef==null and pending.LifetimeReview==null and pending.SharedScopeReview==null and
        closed.CaptureRef==sources.pending.Path.."@"..sources.pending.Sha256 and contact.captureRef==closed.CaptureRef and
        contact.guestVerdict=="Missing-Daybreak" and sel.RunId==l.runId and sel.Session==l.sessionId and
        sel.Run==l.sessionId and sel.VectorSha256==contact.fixture and sel.PlayerA==1 and sel.PlayerB==2 and
        anchor.AnchorTick==l.anchorTick and anchor.ObservedTick==l.anchorSourceTick,
        "different original contact selection or pending closure")
    same(data,pending.Selection,sel)
    for _,key in ipairs({"PlayerA","PlayerB","StartupRef","OwnerReleaseRef","SlotReviewRef","VectorSha256"}) do
        assert(sel[key]==s.setup[key],"different reviewed contact selection")
    end
    same(data,pending.Anchor,anchor)
    same(data,pending.Opening,contact.opening)
    same(data,opening.Registration,closed.A.Registration)
    reference(s,opening.Authority,"contact-opening-authority.jsonl")
    reference(s,opening.Capture,"contact-opening-A.jsonl")
    local script=s.plan.Scripts[1]
    assert(script.Participant=="A:1" and s.plan.Steps[2].Script==script.Path and
        s.plan.Steps[2].ScriptSha256==script.Sha256 and closed.Script.Path==script.Path,
        "different original contact script")
    reference(s,closed.Script,"contact-denial-A.txt",script.Sha256)
    same(data,opening.Script,closed.Script)
    same(data,pending.Script,closed.Script)
    participants(s,original,pending,closed)

    -- These references must already exist. Neither a cue nor a physical edge
    -- supplies a missing read observation.
    local cue=publication(s,sources.cues,"contact-cue-coverage.json")
    assert(cue.Complete==true and cue.DeniedReadRef==null and cue.RestoredReadRef==null and
        data.is_object(sources.reads) and s.src.pin(sources.reads.Sha256) and
        sources.reads.Path~=sources.cues.Path and sources.reads.Sha256~=sources.cues.Sha256,
        "missing distinct original contact read sources")
    same(data,cue.Authority,pending.Authority)
    for _,role in ipairs({"A","B"}) do
        same(data,cue.Clients[role].Log,pending[role].Log)
        same(data,cue.Clients[role].Capture,pending[role].Capture)
    end
    -- The original read producer supplies its own path, independent of the cue file.
    local reads,readPin=document_at(s,sources.reads.Path,sources.reads.Sha256)
    s.readPin=readPin
    for _,key in ipairs({"RunId","Run","Session","HostProcess","HostObservationRef","AnchorTick","BodyId",
                         "DeniedBeginRef","RestoredBeginRef"}) do
        assert(reads[key]~=nil and reads[key]==cue[key],"different original contact read identity")
    end
    local cueRef=sources.cues.Path.."@"..sources.cues.Sha256
    assert(reads.CueCoverageRef==nil or reads.CueCoverageRef==cueRef,"different contact cue source")
    reads.CueCoverageRef=cueRef
    local inputs=import("contact_inputs",s.launch).project(data,pending,reads)
    same(data,inputs,closed.Inputs)
    local result=s.src.contact_originals(data,sel,anchor,opening,closed)
    import("contact_clock",s.launch).bind(l,sel,closed,result.CausalEvidence)
    assert(result.Plan.FinalAuthorityTick==s.plan.FinalTick and result.GuestVerdict=="Missing-Daybreak",
        "unexpected original contact result")
    same(data,result,original.outcomes)
    return result
end

-- Report each client's contact image. The launcher records what it saw before
-- the stop; the closed client logs decide. `logs` holds their original text.
-- Present means that the client reported a written image, never that its pixels
-- were reviewed. A missing image is a result, a contradictory source is not.
function images(data,recorded,logs)
    assert(recorded~=nil and recorded~=null,"missing launcher record daybreakContactImages")
    assert(data.is_object(recorded),"malformed daybreakContactImages: expected an object")
    for role in pairs(recorded) do
        assert(role=="A" or role=="B","malformed daybreakContactImages: unexpected field")
    end
    local result={Basis="client-log-only",NotProved=data.array()}
    for _,role in ipairs({"A","B"}) do
        local state=recorded[role]
        assert(state~=nil,"malformed daybreakContactImages: missing client "..role)
        assert(state=="seen" or state=="missing","malformed daybreakContactImages: unknown state for client "..role)
        local requested,present=false,false
        for line in logs[role]:gmatch("([^\n]*)\n") do
            if line:find("client_frame_readback_request kind=contact ",1,true)==1 then requested=true end
            if line:find("client_frame_readback kind=contact ",1,true)==1 then
                assert(requested,"contact image of client "..role.." was written without a request")
                present=true
            end
        end
        assert(state=="missing" or present,"recorded contact image of client "..role.." is absent from its log")
        result[role]={Requested=requested,Present=present}
    end
    if not (result.A.Present and result.B.Present) then result.NotProved=data.array({"WS-146","WS-098"}) end
    return result
end

-- Called only by live-normalize <original launcher directory> --log-directory=<its logs>.
-- Return nil solely for other modes, which continue through the ordinary reader.
function run(ctx,flags,directory,src,data,dir)
    local s={root=directory,src=src,data=data,files={},records={},gameplay={rootdir=dir,anonymous=true},
        launch={rootdir=path.join(dir,"../launch"),anonymous=true}}
    s.receipt,s.receiptPin=document(s,"result.json")
    if s.receipt.mode~=mode then return end
    s.launcher,s.launcherPin=document(s,"launcher.json")
    local original=intake(s,ctx,flags,dir)
    local result=originals(s,original)
    for file,pin in pairs(s.files) do
        assert(not ctx.cancelled() and os.isfile(file) and not os.islink(file) and hash.sha256(file):upper()==pin,
            "changed original contact source")
    end
    local l=s.launcher
    result.Scope,result.Status=scope,"public-observations-only"
    result.RunId,result.SessionId,result.ControlReceipts=l.runId,l.sessionId,l.controls
    local logs={}
    for _,role in ipairs({"A","B"}) do
        logs[role]=src.read(path.join(s.root,role,"stdout.log"),s.records[role].stdoutSha256,false,67108864)
    end
    result.ContactImages=images(data,l.daybreakContactImages,logs)
    result.Sources={ReceiptSha256=s.receiptPin,LauncherSha256=s.launcherPin,
        MaterializedPlanSha256=l.materializedPlanSha256,SourceSha256=l.sourceSha256,
        StageManifestSha256=l.stageManifestSha256,PinsSha256=l.pinsSha256,ScenarioSha256=l.scenarioSha256,
        ArtifactSha256=l.artifacts,FixtureSha256=l.contact.fixture,PendingSha256=l.contactSources.pending.Sha256,
        SetupSha256=s.setupPin,ReadEvidenceSha256=s.readPin,CueCoverageSha256=l.contactSources.cues.Sha256,
        ClosedSha256=l.contact.closed.Sha256,StartSha256=l.contactClock.startSha256,EndSha256=l.contactClock.endSha256}
    return result
end
