local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
-- Join closed original sources. No process handles, synthetic samples or
-- approval providers enter the observational path.
local json=import("core.base.json",{anonymous=true})
local null=json.purenull
local attempts={Host=1,A=1,B=1,BClean=2,BCrash=3}

local function intake(ctx,flags,directory,src,data)
    local s={data=data,logs=path.absolute(flags["log-directory"],ctx.root),paths={},pins={},files={},
        records={},clients={},captures={},traceLines={},phases={}}
    assert(os.isdir(s.logs) and not os.islink(s.logs) and os.isdir(directory) and not os.islink(directory))
    for key,name in pairs({Launcher="launcher.json",Receipt="result.json",Plan="materialized-plan.json"}) do
        local file=path.join(directory,name)
        local raw,sha=src.read(file)
        s.paths[key],s.pins[key],s.files[file]=file,sha,sha
        s[key:lower()]=data.decode(raw,name)
    end
    local l,r,p=s.launcher,s.receipt,s.plan
    if l.command=="live-session" then
        assert(l.schema==1 and l.result=="pass" and l.released==true and
            l.evidenceLayer=="launcher-collection" and data.is_object(l.logSha256) and
            l.logDirectory=="logs" and s.logs==path.join(path.absolute(directory),"logs") and
            r.sessionId==l.sessionId and
            l.materializedPlan=="materialized-plan.json" and r.materializedPlan==l.materializedPlan,
            "missing closed portable launcher sources")
        s.logSha256=l.logSha256
    end
    local scope=l.mode=="EarlyMovement" and "windows-live-early-movement" or "windows-live"
    assert(r.launcherSha256==s.pins.Launcher and l.materializedPlanSha256==s.pins.Plan and
        r.materializedPlanSha256==s.pins.Plan and l.schemaVersion==1 and l.scope==scope and
        l.subject=="experiences/movement/multiplayer" and r.subject==l.subject and r.run==l.runId and
        r.evidenceLayer=="launcher-collection" and r.launcher=="launcher.json" and r.result=="pass" and
        r.exitCode==0 and type(l.mode)=="string" and l.mode~="" and r.mode==l.mode and p.AnchorTick==l.anchorTick and src.positive(l.sessionId) and src.positive(l.anchorTick) and
        type(l.runId)=="string" and l.runId:match("^[%w][%w._%-]*$") and #l.runId<=128,
        "missing matching completed launcher collection and plan")
    if l.mode=="EarlyMovement" then
        local leaf=path.filename(directory)
        local root=path.join(ctx.root,".data","validation","launch")
        local prepared,cleanup=l.daybreakPreparation,l.providerCleanup
        assert(s.logSha256 and r.error==nil and data.is_object(prepared) and prepared.stage=="provider-ready" and
            prepared.status=="returned" and (cleanup==nil or (data.is_object(cleanup) and
                cleanup.release=="complete" and cleanup.preparation==nil and cleanup.preparationCleanup==nil and
                cleanup.unresolved==nil)) and not flags["full-display-review-input"] and
            not flags["interruption-receipt"] and not flags["peer-expiry-receipt"] and
            path.directory(directory)==root and #leaf==36 and
            leaf:match("^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%x%x%x%x%x%x%x%x$"),
            "EarlyMovement requires an original portable collection")
        -- Pins belong to the original stage, not to the materialized action plan.
        local review,pin=flags["review-input"],flags["review-input-sha256"]
        assert(type(review)=="string" and type(pin)=="string" and src.pin(l.pinsSha256) and
            pin:upper()==l.pinsSha256,"missing or different original EarlyMovement pins")
        local file=path.absolute(review,ctx.root)
        local stage=path.directory(file)
        assert(path.filename(file)=="live.pins.json" and
            path.directory(stage)==path.join(ctx.root,".data/testing/experiences/movement/multiplayer"),
            "expected original stage-adjacent EarlyMovement pins")
        local raw,sha=src.read(file,l.pinsSha256)
        local reviewed=data.decode(raw,"original EarlyMovement pins")
        assert(data.is_object(reviewed) and src.pin(l.scenarioSha256) and reviewed.ScenarioSha256==l.scenarioSha256 and
            src.pin(l.stageManifestSha256) and reviewed.StageManifestSha256==l.stageManifestSha256,
            "different original EarlyMovement scenario or stage")
        local manifest=path.join(stage,"stage","stage.json")
        local manifestRaw,manifestSha=src.read(manifest,l.stageManifestSha256)
        local original=data.decode(manifestRaw,"original EarlyMovement stage")
        assert(data.is_object(original) and original.schema==1 and original.run==path.filename(stage) and
            original.subject==l.subject and original.roleTarget=="windows-x64" and
            original.compactRolePublicationSha256==reviewed.CompactRolePublicationSha256,
            "different original EarlyMovement stage run")
        s.files[file],s.files[manifest],s.reviewedPins=sha,manifestSha,reviewed
        return s
    end
    if flags["review-input"] then
        assert(p.D29Exercise=="AddonDenial" and l.fullDisplayApplicationPins==nil
            and not flags["interruption-receipt"] and not flags["peer-expiry-receipt"]
            and not flags["full-display-review-input"],"separate original AddonDenial intake required")
    elseif flags["full-display-review-input"] then
        assert(l.mode=="Full" and r.mode=="Full" and data.is_object(p.FullDisplay) and
            (p.D29Exercise==nil or p.D29Exercise=="FullDisplay") and l.trialHandoff==nil and r.trialHandoff==nil,
            "ordinary annotated Full required")
        if p.D29Exercise=="FullDisplay" and p.Mode=="Full" then
            assert(data.is_object(l.fullDisplayApplicationPins),"missing closed Full native application byte pins")
        end
    else
        assert(p.FullDisplay==nil and p.D29Exercise==nil and l.d29StartupBinding==nil,
            "missing independently reviewed closed display intake")
    end
    assert(data.is_array(l.processes))
    local identities={}
    for _,entry in ipairs(l.processes) do
        local role=entry.role
        if role~="Blank" then
            assert(attempts[role] and not s.records[role] and entry.attempt==attempts[role] and
                src.positive(entry.identity) and not identities[entry.identity] and src.positive(entry.pid) and
                type(entry.exit)=="number" and entry.exit%1==0 and type(entry.startedAt)=="string" and
                ((role=="BClean" and entry.stop=="Crash") or
                 (role~="BClean" and entry.stop=="Clean" and entry.exit==0)),"invalid launcher role attempt or exit")
            identities[entry.identity]=true
            s.records[role]=entry
        end
    end
    for role in pairs(attempts) do assert(s.records[role],"missing launcher role "..role) end
    return s
end

local function public(s,src,name,header)
    assert(type(name)=="string" and #name<=128 and name:match("^[a-zA-Z0-9][a-zA-Z0-9.%-]*$") and
        name:sub(-1)~=".","invalid public log name")
    local file=src.basename(s.logs,name)
    assert(os.isfile(file) and not os.islink(file) and os.filesize(file)<=67108864,"missing or oversized observation")
    local expected
    if s.logSha256 then
        expected=s.logSha256[name]
        assert(src.pin(expected),"missing original launcher log pin")
    end
    local raw,sha=src.read(file,expected,header)
    assert(not s.files[file],"reused public observation")
    s.files[file]=sha
    assert(raw:sub(-1)=="\n","incomplete observation line")
    local text=raw:gsub("^\239\187\191","")
    for line in text:gmatch("([^\n]*)\n") do
        assert(#line<=65537 and #(line:gsub("\r$",""))<=65536,"oversized observation line")
    end
    return text,#raw
end

local allowed={hostStop=true,admittedPeer=true,retiredPeer=true,committedCue=true,publishState=true,publishCue=true,
    worker=true,validatedWorkerReply=true,workerQualification=true,workerReady=true,workerLost=true,
    workerShutdown=true,workerDisabled=true,appliedLaneInput=true}
local displayRows={viewerDisplaySettings=true,viewerDisplayScheduled=true,viewerDisplay=true}

local function observed(s,trace,src)
    local last=0
    local directions,inputs=s.data.array(),s.data.array()
    local process=trace.processes.authority
    for i,row in ipairs(s.rows) do
        if row.kind=="laneCommit" then
            assert(row.tick==last+1 and s.data.is_object(row.snapshot),"missing consecutive lane state")
            last=row.tick
            local d=row.committedDirection
            if d~=nil then
                assert((row.requestId==null and d==null) or (src.positive(row.requestId) and (d==0 or d==-1 or d==1)),
                    "missing or invalid committed request")
                table.insert(directions,{process=process,sourceSequence=i,tick=row.tick,requestId=row.requestId,committedDirection=d})
            end
        elseif row.kind=="host_input_collected" then
            assert(src.positive(row.peer) and src.positive(row.collectedTick),"untyped host collection")
            for _,k in ipairs({"epoch","inputSequence","targetTick"}) do assert(row[k]==0 or src.positive(row[k])) end
            table.insert(inputs,{process=process,sourceSequence=i,peer=row.peer,epoch=row.epoch,inputSequence=row.inputSequence,
                targetTick=row.targetTick,collectedTick=row.collectedTick})
        else
            assert(allowed[row.kind] or (s.plan.FullDisplay and displayRows[row.kind]),"unexpected authority row")
        end
    end
    assert(last==s.journal.footer.lastTick)
    if #directions>0 then trace.committedDirections=directions end
    if #inputs>0 then trace.hostInputCollected=inputs end
    local clients={}
    for _,client in pairs(s.clients) do clients[client.binding.epoch]=client end
    for _,e in ipairs(s.journal.effects) do
        local admission=s.journal.admissions[e.epoch]
        src.effect(s.journal,e,admission,clients[e.epoch])
        local before=s.commits[e.tick-1].snapshot
        assert(before.bodyId==e.bodyId and admission.sequence<e.collectedRef,"unbound admission or prior body")
        if e.action=="take" then
            assert(e.requestId==nil and before.owner==e.beforeOwner and before.revision==e.beforeRevision,
                "take does not match prior state")
        else
            assert(before.positionMm[1]==e.beforeXMm and s.commits[e.tick].snapshot.positionMm[1]==e.afterXMm and
                (e.afterXMm-e.beforeXMm)*(e.action=="right" and 1 or -1)>0,"motion differs from committed displacement")
        end
    end
    if #s.journal.effects>0 then trace.appliedLaneInputs=s.journal.effects end
end

local function full(ctx,flags,s,src,dir,opt)
    local l=s.launcher
    local trace={schemaVersion=1,scope=l.scope,runId=l.runId,sessionId=identity.decimal(l.sessionId),processes={},
        droppedRecords=s.journal.footer.droppedRecords}
    s.hostTiming=src.lines(public(s,src,s.records.Host.trace))
    for _,role in ipairs({"A","B","BClean","BCrash"}) do
        assert(not ctx.cancelled(),"cancelled observation")
        local r=s.records[role]
        local header=role=="BClean" and r.stopDiagnostics and r.stopDiagnostics.verdict=="crash-exit"
        s.captures[role]=src.lines(public(s,src,r.trace,header))
        s.traceLines[role]=src.lines(public(s,src,r.log))
        s.clients[role]=src.client(s.traceLines[role],s.data)
    end
    local oracle=path.join(dir,"compare/checkpoints.json")
    local oracle_pin=s.data.read(path.join(dir,"plan/pins.json")).OracleDigest:upper()
    local oracle_bytes,sha=src.read(oracle,oracle_pin,false,8388608)
    s.files[oracle]=sha
    local expected=s.data.decode(oracle_bytes,"original Full checkpoints")
    local recipients=import("session.checkpoints",opt).project(ctx,s,src,trace,expected)
    observed(s,trace,src)
    local result,workers=import("session.workers",opt).join(ctx,flags,s)
    assert(s.data.is_array(result.worker) and #result.worker>0,"no independent worker evidence")
    for k,v in pairs(result) do assert(trace[k]==nil); trace[k]=v end
    if flags["full-display-review-input"] then
        local viewer=import("session.viewer",opt).verify(ctx,flags,s,src,dir,recipients,workers,trace)
        assert(s.data.is_object(viewer) and viewer.PlanSha256==s.pins.Plan and
            s.data.is_object(viewer.Settings) and s.data.is_object(viewer.Numeric) and
            viewer.Numeric.Scope=="full-viewer-display-only" and s.data.is_object(viewer.Numeric.Result),
            "missing independent Full display result")
        if s.plan.D29Exercise=="FullDisplay" then
            viewer.MovementRestoration=import("session.display",opt).restore(ctx,flags,s,src,trace,dir)
        end
        trace.viewerDisplay=viewer
        s.completions=workers
    end
    return trace
end

local function unchanged(ctx,state)
    for file,pin in pairs(state.files) do
        if state.logSha256 and path.directory(file)==state.logs then
            assert(state.logSha256[path.filename(file)]==pin,"different original launcher log")
        end
        assert(not ctx.cancelled() and not os.islink(file) and hash.sha256(file):upper()==pin,"source changed during normalization")
    end
end

function run(ctx,flags,directory,src,data,dir)
    local opt={rootdir=dir,anonymous=true}
    local state=intake(ctx,flags,directory,src,data)
    if state.launcher.mode=="EarlyMovement" then
        local early=import("session.early_bytes",opt)
        local function original(leaf)
            return public(state,src,leaf)
        end
        local result=early.verify(state,src,original)
        import("session.worker_lifetimes",opt).verify(state,directory,src)
        local host=state.records.Host
        assert(host.authority=="host.trace.jsonl.authority.jsonl" and
            state.logSha256[host.authority]==host.sourceSha256,"missing sealed EarlyMovement Host authority")
        local journal=src.journal(original(host.authority),data,state.launcher.sessionId,host.identity,true)
        result.WorkerLoaded=early.worker_loaded(state,journal,src,original)
        result.AuthoritySha256=host.sourceSha256
        unchanged(ctx,state)
        return result
    end
    if state.launcher.command=="live-session" then
        import("session.worker_lifetimes",opt).verify(state,directory,src)
    else
        for _,worker in ipairs(state.launcher.workers or {}) do
            assert(not data.is_object(worker.lifetime) or worker.lifetime.sourceLeaf==nil,
                "Portable worker evidence lacks its live-session receipt")
        end
    end
    local host=state.records.Host
    local name=host.trace..".authority.jsonl"
    assert(host.authority==nil or host.authority==null or host.authority=="" or host.authority==name)
    local raw=public(state,src,name)
    state.journal=src.journal(raw,data,state.launcher.sessionId,host.identity,state.plan.FullDisplay~=nil)
    state.rows,state.commits=state.journal.rows,state.journal.commits
    local stop=state.rows[#state.rows]
    assert(stop.kind=="hostStop" and stop.tick==state.journal.footer.lastTick and stop.debt==0 and stop.appExitCode==0 and
        stop.sessionClosed==true and stop.endpointStopped==true and stop.workerAtAppExit==true and stop.workerShutdown==true,
        "missing complete authority stop")
    local result
    if flags["review-input"] then
        import("session.workers",opt).verify_launcher_processes(state)
        result=import("session.denial",opt).run(ctx,flags,state,src,dir)
        assert(result.JournalSha256==state.files[src.basename(state.logs,name)],"different denial journal")
    else
        result=full(ctx,flags,state,src,dir,opt)
    end
    unchanged(ctx,state)
    -- The second value feeds the caller's display input. The result is unchanged.
    return result, state.completions and {state=state,completions=state.completions}
end
