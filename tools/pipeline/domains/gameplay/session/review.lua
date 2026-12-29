-- Read an independently pinned, closed collection only. Never contact a running role.
local json = import("core.base.json",{anonymous=true})

local function one(rows, matches, label)
    local result
    for _,row in ipairs(rows) do
        if matches(row) then assert(not result, "ambiguous " .. label); result = row end
    end
    return assert(result,"missing " .. label)
end

local function copied(ctx,proof,request,src,data,dir)
    assert(data.is_object(request) and request.ProofId==proof and data.is_object(request.Paths) and
           data.is_object(request.Reviewed),"expected ProofId, Paths and Reviewed")
    for k in pairs(request) do assert(k=="ProofId" or k=="Paths" or k=="Reviewed") end
    local p = request.Reviewed
    local captured,hashes = {},{}
    for _,relative in ipairs({"live.lua","session/identity.lua","trial/evidence.lua","session/sources.lua","session/lifetime.lua","session/review.lua",
                              "session/review_motion.lua","plan/materialize.lua"}) do
        local file = path.join(dir,relative)
        local sha = assert(p.Comparers[relative],"missing independently reviewed comparator " .. relative)
        src.read(file,sha)
        hashes[relative]=sha
    end
    for _,name in ipairs({"Result","Launcher","Collection","MaterializedPlan","Registry","Journal","Host","BOriginalCapture",
                          "BReplacementCapture","BOriginalLog","BReplacementLog","BOriginalScript","BReplacementScript","Observer"}) do
        assert(not ctx.cancelled(),"cancelled rejoin review")
        local pin = assert(p[name .. "Sha256"],"missing independent pin " .. name)
        local receipt=(name=="Launcher" or name=="Result" or name=="Collection" or name=="MaterializedPlan"
            or name=="Registry" or name=="Journal")
        local raw = src.read(request.Paths[name],pin,false,receipt and 8388608 or 67108864)
        local dst = path.join(ctx.work_dir,"original-" .. name .. ".txt")
        assert(not os.exists(dst) and not os.islink(dst))
        io.writefile(dst,raw,{encoding="binary"})
        assert(hash.sha256(dst):upper()==pin,"copy changed " .. name)
        captured[name] = raw
    end
    assert(path.filename(request.Paths.Observer)=="rejoin-observer.json")
    local portable=path.join(dir,"session/rejoin-plans.json")
    local current=hash.sha256(portable):upper()
    local registry=data.read(portable)
    assert(current==p.RegistrySha256 or
        (registry.LegacySources[p.RegistrySha256]==true and p.Comparers["session/rejoin-plans.json"]==current),
        "unreviewed variant registry")
    hashes["session/rejoin-plans.json"]=current
    assert(registry.SchemaVersion==1 and registry.Scope=="windows-live-rejoin-variants" and registry.Experience=="movement"
        and registry.TickRateHz==60 and registry.InputLeadTicks==6 and registry.TimeoutSeconds==10)
    captured.declared=registry.Variants[proof]
    return captured,hashes
end

local function plan_inputs(proof,anchor,plan,declared,materializer,raw,src)
    assert(plan.ProofId==proof and plan.AnchorTick==anchor and plan.TimeoutSeconds==10 and #plan.Steps==#declared.steps)
    local kinds = {["host-ready"]="HostReady",["replacement-first-baseline"]="FirstBaseline",
                   ["replacement-retired-old-peer-before-timeout"]="ReplacementInsideTimeout",
                   ["overlap-retired-old-generation"]="ConcurrentReplacement"}
    local scripts = {}
    for i,want in ipairs(declared.steps) do
        local got = plan.Steps[i]
        for _,field in ipairs({"Role","Action","Mode","Signal","Attempt","After","Player"}) do
            assert(got[field] == want[field],"variant step differs at " .. i .. "/" .. field)
        end
        for key,field in pairs({Tick="Tick",By="ByTick",Before="BeforeTick"}) do
            assert(got[field]==(want[key] and (anchor+want[key]) or nil),"variant bound differs at " .. i)
        end
        if want.Action=="Wait" then assert(got.Kind==(kinds[want.Signal] or "ConfirmedTick")) end
        if want.Action=="Start" and want.Role~="Host" then
            local role=want.Role
            local text=materializer.script(declared.scripts[role],anchor)
            assert(raw[role .. "Script"]==text and src.digest(text)==got.ScriptSha256,"reviewed script differs for " .. role)
            scripts[role]=text
        end
    end
    return scripts
end

local function closed(proof,raw,p,data,src)
    local result = data.decode(raw.Result,"result")
    local l = data.decode(raw.Launcher,"launcher")
    local c = data.decode(raw.Collection,"collection")
    if l.command~=nil then
        assert(l.command=="live-session" and l.schema==1 and l.released==true and l.result=="pass"
            and l.evidenceLayer=="rejoin-variant-collection" and l.collectionScope=="windows-live-rejoin-variants"
            and l.host=="windows" and l.target=="windows" and data.is_object(l.logSha256),
            "incomplete portable rejoin release")
        assert(data.is_object(l.variantScriptSha256) and
            l.variantScriptSha256.BOriginal==p.BOriginalScriptSha256 and
            l.variantScriptSha256.BReplacement==p.BReplacementScriptSha256,
            "launched rejoin scripts differ from independently pinned originals")
    end
    assert(result.result=="pass" and result.exitCode==0 and result.coverage==proof and result.mode=="RejoinVariant"
        and result.evidenceLayer=="rejoin-variant-collection" and data.is_array(result.skipped) and #result.skipped==0
        and result.launcher=="launcher.json" and result.variantCollection=="rejoin-collection.json"
        and result.materializedPlan=="materialized-plan.json" and l.schemaVersion==1 and l.variant==proof
        and result.subject=="experiences/movement/multiplayer" and data.is_array(l.processes) and #l.processes==3
        and l.scope=="windows-live-rejoin-variant" and l.mode==result.mode and l.subject==result.subject
        and result.run==p.RunId and l.runId==p.RunId and result.sessionId==p.SessionId and l.sessionId==p.SessionId
        and result.launcherSha256==p.LauncherSha256 and l.materializedPlan==result.materializedPlan
        and l.variantCollection==result.variantCollection,"missing selected completed variant collection")
    assert(src.positive(p.SessionId) and src.positive(l.anchorTick) and type(p.RunId)=="string" and #p.RunId>0)
    for key,field in pairs({SourceSha256="sourceSha256",StageManifestSha256="stageManifestSha256",PinsSha256="pinsSha256",
        MaterializedPlanSha256="materializedPlanSha256",RegistrySha256="variantRegistrySha256",CollectionSha256="variantCollectionSha256"}) do
        assert(src.pin(p[key]) and l[field]==p[key],"launcher differs from " .. key)
    end
    for _,field in ipairs({"variantRegistrySha256","variantCollectionSha256","materializedPlanSha256"}) do
        assert(result[field]==l[field],"result chain differs")
    end
    for _,role in ipairs({"client","server","worker","module"}) do
        assert(src.pin(p.Artifacts[role]) and l.artifacts[role]==p.Artifacts[role],"artifact differs for " .. role)
    end
    local b = c.NativeExpiry.Binding
    assert(c.SchemaVersion==1 and c.CollectionComplete==true and c.ProofId==proof and c.NativeStatus=="before"
        and c.RunId==p.RunId and c.HostProcess==p.Roles.Host and c.AnchorTick==l.anchorTick and c.MaterializedPlan==result.materializedPlan
        and c.RegistrySha256==p.RegistrySha256 and c.MaterializedPlanSha256==p.MaterializedPlanSha256
        and c.NativeExpiry.JournalSha256==p.JournalSha256 and c.ObserverSha256==p.ObserverSha256
        and b.Run==p.SessionId and b.Session==p.SessionId,"collection binding differs")
    local seen,records = {},{}
    for role,key in pairs({Host="Host",B="OldProcess",BClean="NewProcess"}) do
        local identity=p.Roles[role]
        assert(src.positive(identity) and not seen[identity] and identity==b[key] and l.roleIdentities[role]==identity)
        seen[identity]=true
        local r=one(l.processes,function(row) return row.role==role end,role)
        assert(r.identity==identity and r.attempt==(role=="BClean" and 2 or 1) and type(r.exit)=="number")
        records[role]=r
    end
    return l,c,records
end

function verify(ctx,proof,request,src,data,dir)
    assert(ctx.offline==true and (proof=="crash-rejoin-inside-timeout" or proof=="concurrent-same-player"))
    local raw,hashes=copied(ctx,proof,request,src,data,dir)
    local p = request.Reviewed
    local launcher,c,records=closed(proof,raw,p,data,src)
    local declared=raw.declared
    raw.declared=nil
    local opt={rootdir=dir,anonymous=true}
    local scripts=plan_inputs(proof,launcher.anchorTick,data.decode(raw.MaterializedPlan,"materialized plan"),
        declared,import("plan.materialize",opt),raw,src)
    for name,pair in pairs({Host={"Host","trace"},Journal={"Host","authority"},BOriginalCapture={"B","trace"},
        BReplacementCapture={"BClean","trace"},BOriginalLog={"B","log"},BReplacementLog={"BClean","log"}}) do
        local leaf=records[pair[1]][pair[2]]
        assert(path.filename(request.Paths[name])==leaf,"producer basename differs for " .. name)
        if launcher.command then
            assert(launcher.logSha256[leaf]==p[name.."Sha256"],"portable source differs for "..name)
        end
    end
    for _,name in ipairs({"Host","BOriginalCapture","BReplacementCapture","BOriginalLog","BReplacementLog"}) do
        assert(raw[name]:sub(-1)=="\n" and #raw[name]<=67108864,"incomplete or oversized original source "..name)
        for _,line in ipairs(src.lines(raw[name])) do assert(#line<=65536,"oversized source row") end
    end
    local captures={Host=src.rows(raw.Host,data),B=src.rows(raw.BOriginalCapture,data),BClean=src.rows(raw.BReplacementCapture,data)}
    for role,capture in pairs(captures) do src.header(capture[1],p.SessionId,records[role].identity,role=="Host" and "authority" or "client") end
    local logs={B=src.lines(raw.BOriginalLog),BClean=src.lines(raw.BReplacementLog)}
    local observer=data.decode(raw.Observer,"observer")
    assert(observer.SchemaVersion==1 and observer.ProofId==proof and observer.RunId==p.RunId and
        observer.SessionId==p.SessionId and observer.HostProcess==p.Roles.Host and observer.Clock=="launcher-stopwatch")
    if launcher.command then
        assert(observer.TicksPerSecond==1000,"portable launcher stopwatch must use milliseconds")
    end
    local lifetime=import("session.lifetime",opt)
    local life,frame=lifetime.verify(proof,observer,records,logs,captures,c)
    for _,k in ipairs({"OriginalProcess","ReplacementProcess","OriginalStartOrder","OriginalExitOrder",
        "ReplacementStartOrder","ReplacementAttemptOrder","OriginalExitKind"}) do
        assert(life[k]~=nil and life[k]==c.Lifecycle[k],"independent lifecycle differs at " .. k)
    end
    -- Permit an untimed declaration only when its unique matching activation follows.
    local j=src.journal(raw.Journal,data,p.SessionId,p.Roles.Host,true)
    assert(j.footer.lastTick>=c.AnchorTick+254,"journal closes before the final rejoin tick")
    local motion=import("session.review_motion",opt)
    local obs=motion.verify(proof,c,j,src.client(logs.B,data),src.client(logs.BClean,data),scripts,frame,src)
    -- The process witness is on the launcher clock, never the Host timer.
    local witness={Clock=observer.Clock,TicksPerSecond=observer.TicksPerSecond}
    for _,row in ipairs(observer.Rows) do witness[row.Kind]=row.At end
    obs.SourceRefs.ProcessClock=witness
    obs.Lifecycle=life
    obs.ProofId,obs.RunId,obs.SessionId,obs.HostProcess=proof,p.RunId,p.SessionId,p.Roles.Host
    obs.AuthorityJournalSha256,obs.AnchorTick,obs.DroppedRecords=p.JournalSha256,launcher.anchorTick,j.footer.droppedRecords
    for name,sha in pairs(hashes) do assert(hash.sha256(path.join(dir,name)):upper()==sha,"reviewer changed") end
    for key in pairs(raw) do assert(hash.sha256(request.Paths[key]):upper()==p[key .. "Sha256"],"original evidence changed") end
    local output=path.join(ctx.work_dir,"independent-observations.json")
    data.write(output,obs)
    assert(os.filesize(output)<=8388608,"oversized independent observation")
    local verified=data.read(output)
    for _,name in ipairs({"NativeTimer","ProcessClock"}) do
        for key,value in pairs(obs.SourceRefs[name]) do
            assert(verified.SourceRefs[name][key]==value,"changed "..name.." observation at "..key)
        end
    end
    assert(verified.ProofId==proof and verified.RunId==p.RunId and verified.SessionId==p.SessionId and
        verified.HostProcess==p.Roles.Host and verified.AuthorityJournalSha256==p.JournalSha256 and
        verified.Lifecycle.OriginalProcess==p.Roles.B and verified.Lifecycle.ReplacementProcess==p.Roles.BClean and
        verified.NativeExpiry==nil and verified.AnchorTick==launcher.anchorTick,
        "independent evidence differs from closed binding")
    return {ProofId=proof,RunId=p.RunId,SessionId=p.SessionId,EvidenceLayer="independent-rejoin-comparison",
            Result="pass",ResultSha256=p.ResultSha256,LauncherSha256=p.LauncherSha256,CollectionSha256=p.CollectionSha256,
            JournalSha256=p.JournalSha256,EvidenceSha256=hash.sha256(output):upper(),ComparerSha256=hashes,ReviewedInputs=p}
end
