-- Read an independently pinned, closed collection only. Never contact a running role.
local json = import("core.base.json",{anonymous=true})
local moving="crash-rejoin-moving-owner"
local function crash(proof)
    return proof=="crash-rejoin-inside-timeout" or proof==moving
end

function require_a_pins(reviewed)
    for _,key in ipairs({"ACapture","ALog"}) do
        local pin=assert(reviewed[key.."Sha256"],"missing independent pin "..key)
        assert(type(pin)=="string" and #pin==64 and pin:match("^[A-F0-9]+$"),"invalid independent pin "..key)
    end
    return true
end

local function one(rows, matches, label)
    local result
    for _,row in ipairs(rows) do
        if matches(row) then assert(not result, "ambiguous " .. label); result = row end
    end
    return assert(result,"missing " .. label)
end

function verify_registry(proof,pin,current,legacy,comparer)
    local current_registry=current==pin
    assert(current_registry or (proof~=moving and legacy[pin]==true and comparer==current),
        "unreviewed variant registry")
    return current_registry
end

function verify_launcher_command(current_registry,command)
    local portable=current_registry or command~=nil
    assert(not portable or command=="live-session","incomplete portable rejoin release")
    return portable
end

-- Compare listed historical concurrent evidence against the reviewed B-only
-- shape. The original registry is still read and pinned as opaque bytes:
-- the existing allowlist includes a historical PowerShell data file.
function comparison_plan(proof,registry,current_registry)
    local declared=registry.Variants[proof]
    if proof~="concurrent-same-player" or current_registry then return declared end
    local steps={}
    assert(#declared.steps==14 and declared.scripts.A==nil,"wrong concurrent comparer plan")
    for i,step in ipairs(declared.steps) do
        if i==3 or i==4 or i==13 then
            assert(step.Role=="A","wrong concurrent comparer A operation")
        else
            assert(step.Role~="A","unexpected concurrent comparer A operation")
            table.insert(steps,step)
        end
    end
    return {steps=steps,scripts=declared.scripts}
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
    local portable=path.join(dir,"session/rejoin-plans.json")
    local current=hash.sha256(portable):upper()
    local registry=data.read(portable)
    local current_registry=verify_registry(proof,p.RegistrySha256,current,registry.LegacySources,
        p.Comparers["session/rejoin-plans.json"])
    hashes["session/rejoin-plans.json"]=current
    assert(registry.SchemaVersion==1 and registry.Scope=="windows-live-rejoin-variants" and registry.Experience=="movement"
        and registry.TickRateHz==60 and registry.InputLeadTicks==6 and registry.TimeoutSeconds==10)
    captured.declared=comparison_plan(proof,registry,current_registry)
    local passive_a=false
    if proof=="concurrent-same-player" and current_registry then
        local a_start
        for _,step in ipairs(captured.declared.steps) do
            if step.Action=="Start" and step.Role=="A" then
                assert(not a_start and step.Attempt==1 and not step.Script and not step.ScriptSha256,
                    "invalid selected passive A start")
                a_start=step
            end
        end
        passive_a=a_start~=nil
        assert(not passive_a or (#captured.declared.steps==14 and captured.declared.scripts.A==nil),
            "invalid selected passive A registry")
    end
    local names={"Result","Launcher","Collection","MaterializedPlan","Registry","Journal","Host","BOriginalCapture",
                 "BReplacementCapture","BOriginalLog","BReplacementLog","BReplacementScript","Observer"}
    table.insert(names,proof==moving and "AScript" or "BOriginalScript")
    if crash(proof) then
        table.insert(names,"BOriginalExit")
        local exit=request.Paths.BOriginalExit
        assert(type(exit)=="string" and path.filename(exit)=="exit.json" and
            path.filename(path.directory(exit))=="B","wrong original B exit source")
    end
    if proof==moving then
        table.insert(names,"Worker")
        assert(type(request.Paths.Worker)=="string" and path.filename(request.Paths.Worker)=="worker.log",
            "wrong moving-owner source")
    end
    if crash(proof) or passive_a then
        require_a_pins(p)
        local passive=proof==moving and "BOriginalScript" or "AScript"
        assert(not request.Paths[passive] and not p[passive.."Sha256"],"unexpected passive script")
        table.insert(names,"ACapture")
        table.insert(names,"ALog")
    end
    for _,name in ipairs(names) do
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
    return captured,hashes,current_registry,passive_a
end

function verify_plan_inputs(proof,anchor,plan,declared,materializer,raw,src,passive_a)
    assert(plan.ProofId==proof and plan.AnchorTick==anchor and plan.TimeoutSeconds==10 and #plan.Steps==#declared.steps)
    local kinds = {["host-ready"]="HostReady",["replacement-first-baseline"]="FirstBaseline",
                   ["variant-a-first-baseline"]="FirstBaseline",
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
        if want.Action=="Start" and want.Role==(proof==moving and "BOriginal" or "A") then
            assert((crash(proof) or passive_a) and got.Attempt==1 and got.Player==(proof==moving and "B" or "A")
                and declared.scripts[want.Role]==nil and got.ScriptSha256==nil and got.Script==nil,
                "Unexpected passive script or attempt")
        elseif want.Action=="Start" and want.Role~="Host" then
            local role=want.Role
            local text=materializer.script(declared.scripts[role],anchor)
            assert(raw[role .. "Script"]==text and src.digest(text)==got.ScriptSha256,"reviewed script differs for " .. role)
            scripts[role]=text
        end
    end
    return scripts
end

local function closed(proof,raw,p,data,src,current_registry,passive_a)
    local result = data.decode(raw.Result,"result")
    local l = data.decode(raw.Launcher,"launcher")
    local c = data.decode(raw.Collection,"collection")
    -- Only an allowlisted historical registry may omit the launcher command.
    local portable=verify_launcher_command(current_registry,l.command)
    if portable then
        assert(l.schema==1 and l.released==true and l.result=="pass"
            and l.evidenceLayer=="rejoin-variant-collection" and l.collectionScope=="windows-live-rejoin-variants"
            and l.host=="windows" and l.target=="windows" and data.is_object(l.logSha256),
            "incomplete portable rejoin release")
        local actor=proof==moving and "A" or "BOriginal"
        local passive=proof==moving and "BOriginal" or "A"
        assert(data.is_object(l.variantScriptSha256) and l.variantScriptSha256[passive]==nil and
            l.variantScriptSha256[actor]==p[actor.."ScriptSha256"] and
            l.variantScriptSha256.BReplacement==p.BReplacementScriptSha256,
            "launched rejoin scripts differ from independently pinned originals")
    end
    assert(result.result=="pass" and result.exitCode==0 and result.coverage==proof and result.mode=="RejoinVariant"
        and result.evidenceLayer=="rejoin-variant-collection" and data.is_array(result.skipped) and #result.skipped==0
        and result.launcher=="launcher.json" and result.variantCollection=="rejoin-collection.json"
        and result.materializedPlan=="materialized-plan.json" and l.schemaVersion==1 and l.variant==proof
        and result.subject=="experiences/movement/multiplayer" and data.is_array(l.processes)
        and #l.processes==((crash(proof) or passive_a) and 4 or 3)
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
    if crash(proof) or passive_a then
        local a=one(l.processes,function(row) return row.role=="A" end,"original A")
        assert(src.positive(a.identity) and not seen[a.identity] and a.identity==p.Roles.A
            and a.identity==l.roleIdentities.A and a.attempt==1,"Unbound original A")
        records.A=a
    end
    return l,c,records,portable
end

-- Launcher stopwatch ordering is independent of the two Windows QPC samples.
local function moving_originals(raw,p,l,records,observer,data,src,lifetime,j)
    local old,new=records.B,records.BClean
    local exit=data.decode(raw.BOriginalExit,"original B exit")
    local row=observer.Rows[1]
    assert(row.EvidenceId==p.BOriginalExitSha256,"different original B exit digest")
    lifetime.moving_exit(row,exit,old,j.commits[l.anchorTick+150],l.anchorTick)
    local acquisition=observer.Acquisition
    local clock=acquisition.Launcher
    local previous=row.At
    for _,name in ipairs({"requestEntered","requestReturned","startEntered","confirmEntered","confirmReturned",
                         "startReturned","runningObserved","startConfirmed","started"}) do
        local at=clock[name]
        assert(type(at)=="number" and src.positive(at) and previous<=at and at<=observer.Rows[3].At,
            "unordered moving-owner acquisition at "..name)
        previous=at
    end
    assert(acquisition.Pid==new.pid and acquisition.Process==new.identity and acquisition.Capture==new.capture
        and src.pin(acquisition.RunningSha256) and acquisition.RunningSha256==new.runningSha256
        and src.pin(acquisition.TerminalSha256) and acquisition.TerminalSha256==new.terminal_sha256:upper()
        and acquisition.Attempt==2 and clock.clock==observer.Clock and clock.ticksPerSecond==observer.TicksPerSecond
        and row.At<=clock.requestEntered and clock.requestEntered<=clock.requestReturned
        and clock.requestReturned<=observer.Rows[2].At and observer.Rows[2].At<=clock.startEntered,
        "moving-owner replacement request has no ordered exit witness")
    local stop=one(clock.events,function(e) return e.Role=="B" and e.Kind=="stop" end,"original B stop")
    local held=clock.events[stop.Order-1]
    assert(held and held.Order==stop.Order-1 and held.Kind=="barrier" and held.Signal=="original-holds-after-entry"
        and held.Role=="B" and held.Attempt==1 and held.Pid==old.pid and held.Capture==old.capture
        and held.Sha256==old.barriers[held.Signal] and src.pin(held.Sha256) and held.At<=row.At,
        "original B hold not observed before crash")
    local start=clock.events[stop.Order+1]
    assert(clock.events[stop.Order]==stop and stop.Mode=="Crash" and stop.Attempt==1 and stop.Pid==old.pid
        and stop.Capture==old.capture and row.At<=stop.At and stop.At<=clock.requestEntered
        and start and start.Order==stop.Order+1 and start.Kind=="start" and start.Role=="BClean"
        and start.Pid==new.pid and start.Capture==new.capture and start.Attempt==2
        and start.At==clock.started and start.At>=clock.startEntered,"intervening or unrelated replacement operation")

    local worker=l.workers[1]
    assert(#l.workers==1 and worker.role=="Worker" and worker.hostPid==records.Host.pid and worker.stop=="Clean"
        and worker.exit==0 and worker.log=="worker.log" and l.logSha256[worker.log]==p.WorkerSha256
        and raw.Worker:sub(-1)=="\n","unbound moving-owner worker")
    local rows=src.rows(raw.Worker,data)
    local footer=table.remove(rows)
    assert(footer.kind=="worker_footer" and footer.schemaVersion==1 and footer.complete==true
        and footer.pid==worker.pid and footer.incarnation==worker.incarnation and footer.droppedRecords==0
        and footer.attemptedRecords==#rows and footer.writtenRecords==#rows,"incomplete moving-owner worker")
    local seen={}
    for i,r in ipairs(rows) do
        assert(r.kind=="worker_completion" and r.schemaVersion==1 and r.sequence==i and r.pid==worker.pid
            and r.incarnation==worker.incarnation and src.positive(r.requestTick) and type(r.requestId)=="string"
            and r.requestId:match("^[1-9]%d*$") and not seen[r.requestId],"invalid original worker completion")
        seen[r.requestId]=true
    end
    local completion=one(rows,function(r) return r.requestTick==l.anchorTick+150 end,"moving-owner completion")
    return {OriginalExit=row,WorkerCompletion=completion,WorkerSha256=p.WorkerSha256}
end

function verify_tick_references(ticks,retained,data)
    assert(data.is_array(retained) and #retained==#ticks and #ticks>0,"missing replacement publication on reread")
    for index,expected in ipairs(ticks) do
        local row=retained[index]
        assert(data.is_object(row),"invalid replacement publication on reread")
        for key,value in pairs(expected) do
            assert(row[key]==value,"replacement publication differs on reread at tick "..expected.Tick)
        end
    end
end

function verify_passive_a_final(c,life,records,a_final,obs,data)
    local collected=c.OriginalAFinal
    assert(c.PassiveA==true and data.is_object(collected) and a_final and
        collected.epoch==a_final.epoch and collected.tick==a_final.tick and collected.line==a_final.line,
        "original collection passive A final differs")
    local a=assert(obs.SourceRefs.OriginalA,"missing selected original A motion")
    assert(life.AProcess==records.A.identity and life.AProcess==c.Lifecycle.AProcess and
        a.Process==life.AProcess and a.Epoch==records.A.baselineEpoch and a_final and
        a_final.epoch==a.Epoch and a_final.tick==c.AnchorTick+254 and
        a.Final.Tick==a_final.tick and a.Final.RecipientLine==a_final.line and type(a.AfterTransportClosure)=="boolean",
        "selected original A final recipient differs")
end

-- The independent result must never grant closure from a changed publication
-- or from an otherwise passing rejoin with no positive closure observation.
function verify_transport_reference(expected,retained,data)
    local problem="old transport closure differs on reread"
    if expected==nil then
        assert(retained==nil,problem)
        return "unavailable"
    end
    assert(data.is_object(retained),problem)
    for key,value in pairs(expected) do
        assert(retained[key]==value,problem)
    end
    for key in pairs(retained) do
        assert(expected[key]~=nil,problem)
    end
    assert(retained.Status=="observed" or retained.Status=="unavailable",problem)
    return retained.Status
end

function read_observation(output,src,data)
    local raw,digest=src.read(output,nil,false,8388608)
    return data.decode(raw,"independent observations"),digest
end

function read_original_b_capture(raw,src,data,proof,record,portable)
    -- Historical sources may be examined, but cannot acquire this new
    -- interrupted-tail rule merely by carrying generic crash labels.
    return src.rejoin_capture(raw,data,"B",record,portable and crash(proof))
end

function verify(ctx,proof,request,src,data,dir)
    assert(ctx.offline==true and (crash(proof) or proof=="concurrent-same-player"))
    local raw,hashes,current_registry,passive_a=copied(ctx,proof,request,src,data,dir)
    local p = request.Reviewed
    local launcher,c,records,portable=closed(proof,raw,p,data,src,current_registry,passive_a)
    local declared=raw.declared
    raw.declared=nil
    local opt={rootdir=dir,anonymous=true}
    local scripts=verify_plan_inputs(proof,launcher.anchorTick,data.decode(raw.MaterializedPlan,"materialized plan"),
        declared,import("plan.materialize",opt),raw,src,passive_a)
    local files={Host={"Host","trace"},Journal={"Host","authority"},BOriginalCapture={"B","trace"},
        BReplacementCapture={"BClean","trace"},BOriginalLog={"B","log"},BReplacementLog={"BClean","log"}}
    if records.A then files.ACapture={"A","trace"}; files.ALog={"A","log"} end
    local b_capture,b_prefix=read_original_b_capture(raw.BOriginalCapture,src,data,proof,records.B,portable)
    for name,pair in pairs(files) do
        local leaf=records[pair[1]][pair[2]]
        assert(path.filename(request.Paths[name])==leaf,"producer basename differs for " .. name)
        if portable then
            assert(launcher.logSha256[leaf]==p[name.."Sha256"],"portable source differs for "..name)
        end
        if name~="Journal" then
            local decoded=name=="BOriginalCapture" and b_prefix or raw[name]
            assert(decoded:sub(-1)=="\n" and #raw[name]<=67108864,"incomplete or oversized original source "..name)
            for _,line in ipairs(src.lines(decoded)) do assert(#line<=65536,"oversized source row") end
        end
    end
    local captures={Host=src.rows(raw.Host,data),B=b_capture,BClean=src.rows(raw.BReplacementCapture,data)}
    if records.A then captures.A=src.rows(raw.ACapture,data) end
    for role,capture in pairs(captures) do src.header(capture[1],p.SessionId,records[role].identity,role=="Host" and "authority" or "client") end
    local logs={B=src.lines(raw.BOriginalLog),BClean=src.lines(raw.BReplacementLog)}
    if records.A then logs.A=src.lines(raw.ALog) end
    local observer=data.decode(raw.Observer,"observer")
    assert(observer.SchemaVersion==1 and observer.ProofId==proof and observer.RunId==p.RunId and
        observer.SessionId==p.SessionId and observer.HostProcess==p.Roles.Host and observer.Clock=="launcher-stopwatch")
    if portable then
        assert(observer.TicksPerSecond==1000,"portable launcher stopwatch must use milliseconds")
    end
    local lifetime=import("session.lifetime",opt)
    -- Use the complete journal and raw original exit for the B-held cutoff.
    local j=src.journal(raw.Journal,data,p.SessionId,p.Roles.Host,true)
    assert(j.footer.lastTick>=c.AnchorTick+254,"journal closes before the final rejoin tick")
    local life,frame,windows_qpc,a_final
    if proof=="crash-rejoin-inside-timeout" then
        local exit=data.decode(raw.BOriginalExit,"original B exit")
        life,frame,windows_qpc=lifetime.verify(proof,observer,records,logs,captures,c,exit,j,p.BOriginalExitSha256)
        assert(data.is_object(windows_qpc),"missing original B cutoff clock evidence")
    else
        life,frame,windows_qpc,a_final=lifetime.verify(proof,observer,records,logs,captures,c,nil,nil,nil,passive_a or nil)
    end
    for _,k in ipairs({"OriginalProcess","ReplacementProcess","OriginalStartOrder","OriginalExitOrder",
        "ReplacementStartOrder","ReplacementAttemptOrder","OriginalExitKind"}) do
        assert(life[k]~=nil and life[k]==c.Lifecycle[k],"independent lifecycle differs at " .. k)
    end
    local motion=import("session.review_motion",opt)
    local originals
    if proof==moving then originals=moving_originals(raw,p,launcher,records,observer,data,src,lifetime,j) end
    local transport
    if proof=="concurrent-same-player" and current_registry then
        local recipient=one(c.Phases,function(row)
            return row.signal=="variant-replacement-final-recipient"
        end,"final replacement recipient")
        transport={session=p.SessionId,records=records,recipient=recipient,
            beforeCleanup=c.Events[life.OriginalExitOrder-1],exitOrder=life.OriginalExitOrder}
    end
    local obs=motion.verify(proof,c,j,src.client(logs.B,data),src.client(logs.BClean,data),scripts,frame,src,
        logs.A and src.client(logs.A,data),originals,current_registry,transport)
    if passive_a then verify_passive_a_final(c,life,records,a_final,obs,data) end
    -- The process witness is on the launcher clock, never the Host timer.
    local witness={Clock=observer.Clock,TicksPerSecond=observer.TicksPerSecond}
    for _,row in ipairs(observer.Rows) do witness[row.Kind]=row.At end
    obs.SourceRefs.ProcessClock=witness
    if windows_qpc then
        obs.SourceRefs.WindowsQpc=windows_qpc
    elseif originals then
        local exit=originals.OriginalExit
        local commit=j.commits[c.AnchorTick+150]
        obs.SourceRefs.WindowsQpc={Exit=exit.exitObservedQpc,Frequency=exit.exitQpcHz,
            ExitSha256=exit.EvidenceId,BeforeApply=commit.preApplyQpc,Commit=commit.sequence}
    end
    obs.Lifecycle=life
    obs.ProofId,obs.RunId,obs.SessionId,obs.HostProcess=proof,p.RunId,p.SessionId,p.Roles.Host
    obs.AuthorityJournalSha256,obs.AnchorTick,obs.DroppedRecords=p.JournalSha256,launcher.anchorTick,j.footer.droppedRecords
    for name,sha in pairs(hashes) do assert(hash.sha256(path.join(dir,name)):upper()==sha,"reviewer changed") end
    for key in pairs(raw) do assert(hash.sha256(request.Paths[key]):upper()==p[key .. "Sha256"],"original evidence changed") end
    local output=path.join(ctx.work_dir,"independent-observations.json")
    data.write(output,obs)
    local verified,evidenceSha256=read_observation(output,src,data)
    local original=obs.SourceRefs.OriginalBaseline
    for key,value in pairs(original) do
        assert(verified.SourceRefs.OriginalBaseline[key]==value,"original B baseline differs on reread")
    end
    verify_tick_references(obs.SourceRefs.Ticks,verified.SourceRefs.Ticks,data)
    local transport_status=verify_transport_reference(obs.SourceRefs.OldTransportClosure,
        verified.SourceRefs.OldTransportClosure,data)
    if records.A then
        local a=verified.SourceRefs.OriginalA
        assert(a.Process==records.A.identity and a.Epoch==records.A.baselineEpoch
            and verified.Lifecycle.AProcess==a.Process and a.Peer==obs.SourceRefs.OriginalA.Peer
            and a.Player==obs.SourceRefs.OriginalA.Player and a.Admission==obs.SourceRefs.OriginalA.Admission,
            "Original A identity differs on reread")
        if passive_a then
            assert(a.AfterTransportClosure==obs.SourceRefs.OriginalA.AfterTransportClosure,
                "Original A closure relation differs on reread")
        end
        for _,sample in ipairs({"Baseline","Hold","Final"}) do
            for key,value in pairs(obs.SourceRefs.OriginalA[sample]) do
                assert(a[sample][key]==value,"Original A source differs on reread")
            end
        end
    end
    local clocks={"NativeTimer","ProcessClock"}
    if obs.SourceRefs.WindowsQpc then table.insert(clocks,"WindowsQpc") end
    for _,name in ipairs(clocks) do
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
            TransportClosureStatus=proof=="concurrent-same-player" and transport_status or nil,
            OriginalAContinuityStatus=passive_a and (transport_status=="observed" and verified.SourceRefs.OriginalA.AfterTransportClosure==true and "observed" or "unavailable") or nil,
            JournalSha256=p.JournalSha256,EvidenceSha256=evidenceSha256,ComparerSha256=hashes,ReviewedInputs=p}
end
