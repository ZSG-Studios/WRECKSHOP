local path_guard=import("path_guard",{rootdir=os.scriptdir(),anonymous=true})
-- Selected Windows game data specialization of the original Daybreak lifecycle.
-- No ordinary-mode alias and no replacement for independent paired review.
local pcall=import("lib.lua.pcall",{anonymous=true})
local bytes=import("core.base.bytes",{anonymous=true})
local ids=import("identity",{rootdir=path.join(os.scriptdir(),"../gameplay/session"),anonymous=true})
local selected_row=import("selected_row",{rootdir=path.join(os.scriptdir(),"../gameplay/trial"),anonymous=true})
local trial_acceptance=import("trial_acceptance",{rootdir=path.join(os.scriptdir(),"../launch"),anonymous=true})
local modes={GameplayZero="zero",GameplayImpaired="impaired"}
local function number(v) return type(v)=="number" and v>0 and v%1==0 and v<=9007199254740991 end
local function pin(v) return type(v)=="string" and #v==64 and v:match("^[A-F0-9]+$") end
local function sha(raw) return hash.sha256(bytes.new(raw)):upper() end
local function ordinary(file)
    assert(type(file)=="string" and path.is_absolute(file) and not file:find("%z"),"invalid selected original path")
    for part in file:gmatch("[^/\\]+") do assert(part~="." and part~="..","invalid selected path component") end
    path_guard.check(file,"redirected selected original path")
    return file
end
local function publish(file,raw)
    ordinary(file);assert(not os.exists(file),"preserving original selected artifact")
    local f=assert(io.open(file,"wb"));local wrote=pcall(function() f:write(raw) end)
    local closed,result=pcall(f.close,f)
    assert(wrote and closed and result==true,"selected artifact publication failed; original retained")
    assert(io.readfile(file,{encoding="binary"})==raw,"selected artifact differs after closure")
    return sha(raw)
end
local function u64(v)
    local digits=type(v)=="string" and v or ids.decimal(v)
    assert(digits:match("^%d+$") and (#digits==1 or digits:sub(1,1)~="0"),"noncanonical selected UInt64")
    local out={}
    for _=1,8 do
        local quotient,carry="",0
        for i=1,#digits do
            local n=carry*10+tonumber(digits:sub(i,i));local d=math.floor(n/256);carry=n%256
            if #quotient>0 or d>0 then quotient=quotient..d end
        end
        out[#out+1]=string.char(carry);digits=#quotient>0 and quotient or "0"
    end
    assert(digits=="0","selected UInt64 exceeds native representation")
    return table.concat(out)
end
local function binary_pin(value)
    assert(pin(value),"missing selected original image digest")
    return (value:gsub("%x%x",function(pair) return string.char(tonumber(pair,16)) end))
end
local function actual_attempt(ctx,r,expected)
    local found
    for _,a in ipairs(ctx.launch_record.processes) do if a.role==r.role then
        assert(not found and a.attempt==1 and a.pid==r.pid and a.capture==r.native_capture and a.closed==true and
            a.code==0 and a.terminal_sha256:upper()==r.terminalSha256 and type(a.startedAt)=="string" and
            type(a.exitedAt)=="string" and a.startedAt<a.exitedAt,"selected original supervisor closure differs")
        found=a
    end end
    assert(found and found==expected,"selected original supervisor object or lifetime unavailable")
    return found
end

-- `scan` refreshes the original sources and returns the latest Host tick.
function await(predicate,scan,by,until_time)
    while true do
        local latest=scan()
        local value=predicate();if value then return value end
        if by then assert(latest<=by,"selected original observation cutoff missed") end
        assert(os.mclock()<until_time,"selected original observation unavailable");os.sleep(10)
    end
end

-- The Host journal is buffered, so a client can log its baseline before the
-- admission row reaches disk. Absence means wait. A contradiction refuses.
function startup_sample(signal,anchor,record,records,obs)
    local found
    for _,v in ipairs(obs.client_rows(record) or {}) do
        if signal.Kind=="FirstBaseline" and v.baseline then assert(not found,"ambiguous selected first baseline");found=v
        elseif signal.Kind=="ObservedOwner" and v.tick>=anchor+30 and v.owner~=nil then
            local admission=obs.admissions[record.baselineEpoch]
            if admission and v.owner==obs.decimal(admission.player) then found=found or v end
        end
    end
    if not found then return nil end
    assert(found.tick<=signal.ByTick and found.positionMm[1]==-100 and found.positionMm[2]==0 and
        found.positionMm[3]==0 and found.contacts==0,"selected original baseline/setup differs")
    if signal.Kind=="FirstBaseline" then
        if record.role=="A" then assert(found.owner==nil,"selected A baseline already owned")
        else
            local a=assert(obs.admissions[records.A.baselineEpoch],"selected original A admission unavailable")
            assert(found.owner==obs.decimal(a.player),"selected B baseline does not observe original A ownership")
        end
        local admission=obs.admissions[found.epoch]
        if not admission then return nil end
        assert(admission.tick<=found.tick,"selected baseline precedes original admission")
    end
    return found
end

-- Returns concrete hooks for prepare_owned, not a runnable alternate launcher.
function prepare_trial(ctx,input,flags,deadline,data)
    local leg=assert(modes[input.mode],"explicit selected gameplay mode required")
    assert(ctx.host=="windows" and not ctx.slot and not ctx.offline and input.trial==true and
        type(data)=="table" and type(input.trialRoot)=="string" and os.isdir(input.trialCwd),"reviewed selected stage unavailable")
    local opt={rootdir=ctx.root,anonymous=true}
    local native=import("tools.pipeline.domains.launch.process",opt)
    local public=import("tools.pipeline.domains.launch.public",opt)
    input.trialRoute=assert(public.trial_route(ctx,native.environment(ctx),path.filename(input.trialRoot),input.mode))
    local root=ordinary(input.trialRoot);local label=path.filename(root)
    local logs=ordinary(path.join(ctx.root,".data/logs/experiences/movement/multiplayer",label))
    local owner,plan,selection,selection_sha,acceptance_sha,accepted,worker_birth,worker_start
    local row_fact,row_sha,closed_source,completed
    local hook={scope="windows-gameplay-"..leg,selected=true}
    local baseline_phases={}
    local function budget() owner.budget();input.verify();assert(os.mclock()<deadline,"selected original deadline elapsed") end
    local function source_file(name) return ordinary(path.join(root,name)) end
    local script=source_file("supplemental-gameplay-"..leg.."-A.txt")
    local function retained(row)
        assert(row and row.originalRef and row.originalRaw and owner.obs.journal[row.sequence]==row,"selected occurrence is not retained original")
        return row
    end
    function hook.initialize(value)
        assert(not owner and value.obs.data==data and value.records and value.phases and value.provider and value.connection,
            "selected observations require the original per-leg lossless codec")
        owner=value
        assert(not os.exists(logs) and not os.exists(script) and not os.exists(source_file("game-selection.bin")) and
            not os.exists(source_file("game-selection.pending")) and not os.exists(source_file("game-acceptance.bin")) and
            not os.exists(source_file("game-acceptance.pending")) and
            #os.files(path.join(ctx.work_dir,"worker.log.lifetime-*"))==0,"preserving original selected run data")
        os.mkdir(logs)
    end
    function hook.role_request(role,request)
        assert(role=="Host" or role=="A" or role=="B","unselected gameplay role")
        local trace=path.join(logs,role=="Host" and "host.trace.jsonl" or "client-"..role:lower()..".trace.jsonl")
        request.trace=trace;request.envs.WRECKSHOP_LIVE_TRACE=trace
        if role~="Host" then
            assert(accepted and selection_sha and acceptance_sha,"selected clients require actual same-Host Bound")
            request.envs.WRECKSHOP_CLIENT_CAPTURE=trace
            request.selectionSha256=selection_sha;request.acceptanceSha256=acceptance_sha
            if role=="A" then
                assert(plan and request.launched and request.launched.Script==script and request.argv[6]=="--script" and
                    request.argv[7]==script and hash.sha256(script):upper()==plan.ScriptSha256,"original selected A script differs")
            else assert(#request.argv==5 and not request.launched.Script,"selected B must remain passive") end
        end
    end
    function hook.build_plan(source_tick)
        budget();assert(not plan and number(source_tick),"selected original plan reused")
        local host=assert(owner.records.Host)
        local commit=retained(owner.obs.commits[source_tick]);assert(commit.kind=="laneCommit" and commit.snapshotStatus=="observed","selected native anchor absent")
        local ready
        for _,r in pairs(owner.obs.journal) do if r.kind=="workerReady" then
            assert(not ready,"selected setup requires one original Worker");ready=retained(r)
        end end
        ready=assert(ready,"selected original worker Ready unavailable")
        assert(owner.obs.decimal(ready.incarnation)=="1","selected original Worker incarnation differs")
        -- The original native collector publishes this actual start before
        -- Ready and retains its writer for terminal append. Missing/incomplete
        -- publication refuses; Ready PID/incarnation cannot fabricate a birth.
        local file=path.join(ctx.work_dir,"worker.log.lifetime-1.jsonl")
        assert(os.isfile(file) and not os.islink(file),"native original Worker birth is not published before selected Host Bound")
        local raw=io.readfile(file,{encoding="binary"});assert(#raw<=4096,"selected Worker start source oversized")
        local line=assert(raw:match("^([^\r\n]+)\n"),"selected Worker start row incomplete")
        assert(raw==line.."\n","original Worker already has terminal data; no pre-Bound birth publication")
        local start=data.decode(line,file)
        assert(start.schema==1 and start.event=="started" and start.incarnation==1 and start.pid==ready.workerPid and
            start.parentPid==host.pid and type(start.birthId)=="string" and start.birthId:match("^[1-9]%d*$") and
            type(start.parentBirthId)=="string" and start.parentBirthId:match("^[1-9]%d*$") and
            start.sourceId=="windows-host-"..ids.decimal(host.pid).."-"..start.parentBirthId and
            start.startedRef=="worker.log.lifetime-1.jsonl#1" and number(start.startSequence),"selected early Worker identity differs")
        for _,r in pairs(owner.obs.journal) do assert(not(r.kind=="workerLost" and r.incarnation==1),"original selected Worker already retired") end
        worker_start={source=file,raw=line,observed=start,ready=ready};worker_birth=data.decode(start.birthId,"original selected Worker birth")
        assert(worker_birth~=owner.run and worker_birth~=owner.captures.Host,"selected original Worker identity aliases Host/run")
        local anchor=source_tick+2700;local segment=anchor+812;local final=anchor+869
        assert(final<=9007199254740991,"selected original window overflow")
        local lines={string.format("%.0f %.0f take\n",anchor+24,anchor+30)}
        for event=0,4 do lines[#lines+1]=string.format("%.0f %.0f right\n",segment-4+event,segment+12+event) end
        local script_sha=publish(script,table.concat(lines))
        plan={SchemaVersion=1,Mode=input.mode,Subject=owner.stock.Subject,AnchorTick=anchor,AnchorSourceTick=source_tick,
            AnchorLeadTicks=2700,SegmentTick=segment,FinalTick=final,BeforeB="supplemental-a-owned",ScriptSha256=script_sha,
            Scripts={["A:1"]={Path=script,Sha256=script_sha}},Steps={
                {Action="Start",Role="Host",Attempt=1},{Action="Start",Role="A",Attempt=1,Script=script,ScriptSha256=script_sha},
                {Action="Start",Role="B",Attempt=1}},Signals={
                ["supplemental-a-baseline"]={Kind="FirstBaseline",SourceRole="A",ByTick=anchor+20},
                ["supplemental-a-owned"]={Kind="ObservedOwner",SourceRole="A",ByTick=anchor+784},
                ["supplemental-b-baseline"]={Kind="FirstBaseline",SourceRole="B",ByTick=anchor+784},
                ["supplemental-drain"]={Kind="ConfirmedTick",SourceRole="Host",Tick=final}}}
        -- This codec exposes write/read; no generic JSON encoder may collapse wide ids.
        local path_plan=path.join(ctx.work_dir,"materialized-plan.json")
        data.write(path_plan,plan);local raw_plan=io.readfile(path_plan,{encoding="binary"})
        publish(source_file("materialized-plan.json"),raw_plan)
        local native=io.readfile(host.authority,{encoding="binary"});local at,line_number=1,0;local span,offset
        while true do local ending=native:find("\n",at,true);if not ending then break end
            line_number=line_number+1
            if line_number==commit.sequence+1 then offset=at-1;span=native:sub(at,ending);break end
            at=ending+1
        end
        trial_acceptance.require_original_row(span,offset,commit.originalRaw)
        assert(selected_row.valid_length(#span),"selected retained anchor exceeds the 8192-byte envelope")
        row_sha=sha(span)
        row_fact={Run=owner.run,Session=owner.run,HostProcess=host.identity,WorkerProcess=worker_birth,Tick=source_tick,
            SourceSequence=commit.sequence,SourceByteOffset=offset,SourceByteLength=#span}
        local source={owner.run,owner.run,host.identity,worker_birth,source_tick,commit.sequence}
        local raw="WSGTSEL1"..u64(1)..u64(3)..u64(input.mode=="GameplayZero" and 0 or 1)..u64(owner.run)..u64(owner.run)..
            u64(host.identity)..u64(worker_birth)..binary_pin(input.pins.StageManifestSha256)..binary_pin(input.pins.ArtifactSha256.server)..
            binary_pin(input.pins.ArtifactSha256.client)..binary_pin(input.pins.TrialMismatchSha256)..binary_pin(input.pins.ArtifactSha256.worker)..binary_pin(script_sha)..u64(1)
        for _,v in ipairs(source) do raw=raw..u64(v) end
        raw=raw..u64(anchor)..u64(segment)..u64(final)
        for _,v in ipairs(source) do raw=raw..u64(v) end
        raw=raw..u64(offset)..u64(#span)..binary_pin(row_sha)..u64(2700)..u64(0)..string.rep("\0",64)
        assert(#raw==512,"selected native fixed record layout differs")
        selection=raw;owner.provider.plan=plan;return plan
    end
    local function wait(ops,predicate,by)
        local lead=plan and math.max(0,plan.AnchorTick-(owner.records.Host.latest_tick or 0)) or 0
        -- Original pre-B ownership observation includes the declared anchor lead.
        local until_time=math.min(deadline,os.mclock()+30000+math.ceil(lead/60)*1000)
        return await(predicate,function() budget();ops.check();owner.scan();return owner.records.Host.latest_tick end,by,until_time)
    end
    function hook.barrier(name,r,ops)
        if name=="host-ready" then return nil end
        local sample
        if name=="supplemental-host-bound" then
            assert(r.role=="Host" and plan and selection and not accepted,"selected Host binding reused")
            local file=source_file("game-selection.bin");local pending=source_file("game-selection.pending")
            selection_sha=publish(pending,selection);assert(not os.exists(file),"selected immutable selection already exists")
            os.mv(pending,file);assert(hash.sha256(file):upper()==selection_sha,"selected immutable publication differs")
            local actual=wait(ops,function()
                if os.isfile(source_file("game-acceptance.bin")) then return io.readfile(source_file("game-acceptance.bin"),{encoding="binary"}) end
            end,plan.AnchorTick-1)
            trial_acceptance.require_bound(selection,actual,os.exists(source_file("game-acceptance.pending")))
            acceptance_sha=sha(actual)
            accepted={status="host-bound",mode=input.mode,runId=label,pid=r.pid,capture=r.native_capture,
                stageSha256=input.pins.StageManifestSha256,acceptanceSha256=acceptance_sha,selectionSha256=selection_sha,
                planSha256=hash.sha256(source_file("materialized-plan.json")):upper(),run=owner.run,session=owner.run,
                host=r.identity,worker=worker_birth,anchorTick=plan.AnchorTick}
            sample={originalRef=source_file("game-acceptance.bin"),originalRaw=actual,selection=accepted}
        elseif name=="supplemental-drain" then
            sample=wait(ops,function()
                local commit=owner.obs.commits[plan.FinalTick];if not commit then return end
                for _,row in pairs(owner.obs.journal) do if row.kind=="gameplayTrialEnd" then
                    assert(row.leg==leg and row.result=="finished" and row.tick==plan.FinalTick and row.finalTick==plan.FinalTick and
                        row.sequence>commit.sequence,"selected original T+57 finish differs");return retained(row)
                end end
            end,plan.FinalTick+1)
        else
            local signal=assert(plan.Signals[name],"unknown selected original barrier")
            sample=wait(ops,function()
                local found=startup_sample(signal,plan.AnchorTick,r,owner.records,owner.obs)
                if found then
                    if signal.Kind=="FirstBaseline" then
                        r.baselineEpoch=found.epoch
                        baseline_phases[#baseline_phases+1]={role=r.role,attempt=1,process=r.identity,signal=name,
                            log="client-"..r.role:lower()..".log",line=found.line,tick=found.tick,epoch=data.decode(found.epoch,"selected baseline epoch")}
                    end
                    return found
                end
            end,signal.ByTick)
        end
        owner.phases[name]=sample
        local proof={name=name,role=r.role,attempt=1,pid=r.pid,capture=r.native_capture,sha256=sha(sample.originalRaw)}
        if sample.selection then proof.selection=sample.selection end
        return proof
    end
    function hook.execute(ops)
        ops.start("Host",1);ops.barrier("Host","host-ready")
        wait(ops,function()
            if not owner.records.Host.latest_tick or owner.records.Host.latest_tick<=0 then return end
            for _,row in pairs(owner.obs.journal) do if row.kind=="workerReady" then return retained(row) end end
        end)
        hook.build_plan(owner.records.Host.latest_tick)
        ops.barrier("Host","supplemental-host-bound");ops.start("A",1)
        ops.barrier("A","supplemental-a-baseline");ops.barrier("A","supplemental-a-owned")
        ops.start("B",1);ops.barrier("B","supplemental-b-baseline");ops.barrier("Host","supplemental-drain")
        ops.stop("B","Clean");ops.stop("A","Clean");ops.stop("Host","Clean");return true
    end
    function hook.confirm_start(role,request)
        budget()
        if role~="Host" then
            assert(accepted and request.selectionSha256==selection_sha and request.acceptanceSha256==acceptance_sha and
                io.readfile(source_file("game-selection.bin"),{encoding="binary"})==selection and
                hash.sha256(source_file("game-selection.bin")):upper()==selection_sha and
                hash.sha256(source_file("game-acceptance.bin")):upper()==acceptance_sha and
                not os.exists(source_file("game-acceptance.pending")),"original selected startup bytes changed before admission")
            if role=="A" then assert(hash.sha256(script):upper()==plan.ScriptSha256,"original selected A script changed before admission")
            else assert(role=="B" and not request.launched.Script,"selected passive B request changed") end
        end
        return true
    end
    function hook.complete(rows)
        budget();assert(accepted and owner.phases["supplemental-drain"],"selected original Host finish unavailable")
        for _,role in ipairs({"Host","A","B"}) do
            local r=assert(owner.records[role]);local row=assert(rows[role])
            assert(r.stop_mode=="Clean" and row.code==0 and row.cancelled==false and row.timed_out==false,
                "selected original role did not close cleanly")
            actual_attempt(ctx,r,assert(owner.original_attempts[role]).source)
        end
        assert(owner.records.Host.authority_end and owner.records.A.capture_end and owner.records.B.capture_end,
            "selected original capture/footer unavailable")
        hook.confirm_start("A",owner.requests.A);hook.confirm_start("B",owner.requests.B)
        assert(hash.sha256(source_file("materialized-plan.json")):upper()==accepted.planSha256,
            "original selected plan changed before completion")
        completed=true;return true
    end
    function hook.closed(_)
        assert(completed,"selected original collection not completed")
        hook.confirm_start("A",owner.requests.A);hook.confirm_start("B",owner.requests.B)
        assert(hash.sha256(source_file("materialized-plan.json")):upper()==accepted.planSha256,
            "original selected plan changed before closed collection")
        local host=owner.records.Host;local host_attempt=actual_attempt(ctx,host,assert(owner.original_attempts.Host).source)
        local native_lifetimes=import("tools.pipeline.domains.launch.worker_lifetimes",opt).read(ctx.work_dir,host_attempt,data)
        assert(#native_lifetimes.processes==1,"selected original Worker lifetime inventory differs")
        local w=native_lifetimes.processes[1]
        local original_start=io.readfile(worker_start.source,{encoding="binary"}):match("^([^\r\n]+)\n")
        assert(original_start==worker_start.raw,"original pre-Bound Worker birth row changed before closure")
        assert(w.incarnation==1 and w.exitCode==0 and w.birthId==ids.decimal(worker_birth) and
            w.pid==worker_start.observed.pid and w.parentBirthId==worker_start.observed.parentBirthId and
            w.startSequence==worker_start.observed.startSequence,"selected closed Worker differs from original pre-Bound birth")
        local originals={};local records=data.array()
        local function copy(source,leaf)
            local pin=hash.sha256(source):upper();local destination=path.join(logs,leaf)
            if source~=destination then assert(not os.exists(destination),"selected flat original already exists");os.cp(source,destination) end
            assert(hash.sha256(destination):upper()==pin,"selected flat original differs");originals[leaf]=pin
        end
        copy(path.join(ctx.work_dir,"worker.log"),"worker.log")
        copy(path.join(ctx.work_dir,w.sourceLeaf),w.sourceLeaf)
        copy(host.authority,"host.trace.jsonl.authority.jsonl")
        for _,role in ipairs({"Host","A","B"}) do
            local r=owner.records[role];local a=actual_attempt(ctx,r,assert(owner.original_attempts[role]).source);local stem=role=="Host" and "host" or "client-"..role:lower()
            copy(r.stdout,stem..".log")
            if role~="Host" then copy(r.capture,stem..".trace.jsonl") end
            records[#records+1]={role=role,attempt=1,identity=r.identity,pid=r.pid,capture=r.native_capture,
                startedAt=a.startedAt,exitedAt=a.exitedAt,birthId=a.birthId,exitTime=a.exitTime,exit=a.code,stop="Clean",
                log=stem..".log",trace=role~="Host" and stem..".trace.jsonl" or nil,
                authority=role=="Host" and "host.trace.jsonl.authority.jsonl" or nil,terminalSha256=r.terminalSha256,
                baselineEpoch=r.baselineEpoch and data.decode(r.baselineEpoch,"selected original epoch") or nil}
        end
        local worker={role="Worker",identity=worker_birth,pid=w.pid,run=owner.run,host=host.identity,
            parentPid=host.pid,parentStartedAt=host_attempt.startedAt,parentBirthId=w.parentBirthId,
            startedAt=w.startedAt,exitedAt=w.exitedAt,exit=0,log="worker.log",sha256=originals["worker.log"],
            incarnation=w.incarnation,birthId=w.birthId,sourceId=w.sourceId,startSequence=w.startSequence,
            exitSequence=w.exitSequence,startedRef=w.startedRef,exitedRef=w.exitedRef,exitTime=w.exitTime,lifetime=w}
        closed_source={mode=input.mode,run=owner.run,identity=owner.run,runId=label,dir=logs,collectionDir=root,
            anchorTick=plan.AnchorTick,planSha256=accepted.planSha256,originals=originals,records=records,worker=worker,
            phases=baseline_phases,retainedFact=row_fact,retainedRowSha256=row_sha,active={},released=false,
            normalIdentitySetup=true,deadlinesMet=true}
        return closed_source
    end
    -- Root calls this only after every real owned release operation succeeded.
    -- Public Launch separately requires its actual final record.released=true.
    function hook.released()
        if not closed_source then return true end -- No collection or passing source was produced.
        assert(closed_source and not ctx.daybreak_private_custody and ctx.daybreak_release_result and
            ctx.daybreak_release_result.complete==true,"selected original custody is not released")
        closed_source.released=true;return true
    end
    return hook
end
