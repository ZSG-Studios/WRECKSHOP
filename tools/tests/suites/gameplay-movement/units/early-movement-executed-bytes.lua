function check(dir,data)
    local json=import("core.base.json",{anonymous=true})
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local opts={rootdir=dir,anonymous=true}
    local early,src=import("early_bytes",opts),import("sources",opts)
    local controls=0
    local function refused(run,reason)
        local ok,failure=pcall(run)
        assert(not ok and tostring(failure):find(reason,1,true),"missing refusal: "..reason)
        controls=controls+1
    end
    local sha,other=string.rep("A",64),string.rep("B",64)
    local line="movement_script_loaded sha256="..sha
    assert(early.script_witness("startup\n"..line.."\n",sha,src).Line==2)
    assert(early.script_witness("startup\n",nil,src)==nil)
    refused(function() early.script_witness("startup\n",sha,src) end,"missing original movement")
    refused(function() early.script_witness(line.."\n",other,src) end,"mismatched original")
    refused(function() early.script_witness(line.."\n"..line.."\n",sha,src) end,"duplicate or mismatched")
    local input="client_input local_us=1 epoch=1 sequence=1"
    assert(early.script_witness(line.."\n"..input.."\n",sha,src).Line==1)
    refused(function() early.script_witness(input.."\n"..line.."\n",sha,src) end,"follows original client input")
    refused(function() early.script_witness(line.."\n",nil,src) end,"unexpected")

    local function role_case(change)
        local commit=string.rep("c",40)
        local artifacts={server=sha,client=other,worker=string.rep("C",64),module=string.rep("D",64)}
        local sourcePin,stagePin,pinsPin,compactPin=string.rep("1",64),string.rep("2",64),
            string.rep("3",64),string.rep("4",64)
        local reviewedPins={Commit=commit,SourceSha256=sourcePin,StageManifestSha256=stagePin,
            ArtifactSha256=table.copy(artifacts)}
        local launcher={command="live-session",host="windows",target="windows",arch="x86_64",result="pass",released=true,
            subject="experiences/movement/multiplayer",collectionScope="windows-live-early-movement",
            artifacts=artifacts,sourceSha256=sourcePin,stageManifestSha256=stagePin,pinsSha256=pinsPin,
            source={before={sha256=sourcePin,commit=commit},after={sha256=sourcePin,commit=commit}},
            processes=data.array(),roleIdentities={}}
        local plan={SchemaVersion=1,Mode="EarlyMovement",Subject=launcher.subject,Experience="movement",
            Steps=data.array()}
        local state={data=data,launcher=launcher,plan=plan,pins={},reviewedPins=reviewedPins,records={},logSha256={}}
        local stdout={}
        for i,role in ipairs({"Host","A","B"}) do
            local stem=({"host","client-a","client-b"})[i]
            local script=role=="A" and sha or nil
            local text=script and line.."\n" or "startup\n"
            local row={role=role,directory=role,attempt=1,closed=true,cleanup_failed=false,substep="complete",
                stop="Clean",exit=0,code=0,outer=0,startedAt="2026-12-30T00:00:00.0000000Z",
                exitedAt="2026-12-30T00:00:01.0000000Z",identity=i+100,pid=i+60,
                capture=string.rep(tostring(i),32),runningSha256=sha,exitSha256=sha,terminal_sha256=sha,
                streams=data.array({{name="stdout",state="closed",bytes=#text},{name="stderr",state="closed",bytes=0}}),
                log=stem..".log",stderr=stem..".stderr.log",stdoutSha256=sha,stderrSha256=sha,
                checkedRole=role,checkedAttempt=1,checkedImageSha256=role=="Host" and artifacts.server or artifacts.client,checkedScriptSha256=script}
            row.imageCheckedMs=20
            row.imageHold={status="held",sha256=row.checkedImageSha256,pid=row.pid,sinceMs=10,acquiredMs=30}
            launcher.roleIdentities[role]=row.identity
            state.logSha256[row.log],state.logSha256[row.stderr]=sha,sha
            stdout[row.log]=text
            table.insert(launcher.processes,row)
            table.insert(plan.Steps,{Action="Start",Role=role,Attempt=1,Script=script and "original-A" or nil,ScriptSha256=script})
        end
        local a=launcher.processes[2]
        if change=="attempt" then a.attempt=2
        elseif change=="image" then a.checkedImageSha256=sha
        elseif change=="script" then a.checkedScriptSha256=other
        elseif change=="capture" then a.capture=launcher.processes[3].capture
        elseif change=="failed" then a.exit=1
        elseif change=="missing-terminal" then a.terminal_sha256=nil
        elseif change=="wrong-stdout-pin" then state.logSha256[a.log]=other
        elseif change=="wrong-stdout-extent" then a.streams[1].bytes=a.streams[1].bytes+1
        elseif change=="missing-checked-role" then a.checkedRole=nil
        elseif change=="wrong-checked-role" then a.checkedRole="B"
        elseif change=="missing-checked-attempt" then a.checkedAttempt=nil
        elseif change=="wrong-checked-attempt" then a.checkedAttempt=2
        elseif change=="string-checked-attempt" then a.checkedAttempt="1"
        elseif change=="missing-hold" then a.imageHold=nil
        elseif change=="refused-hold" then a.imageHold.status="refused"
        elseif change=="unavailable-hold" then launcher.roleInputHold={status="unavailable"}
        elseif change=="hold-image" then a.imageHold.sha256=sha
        elseif change=="hold-pid" then a.imageHold.pid=a.pid+1
        elseif change=="hold-after-check" then a.imageHold.sinceMs=25
        elseif change=="hold-lost-before-check" then a.imageHold.acquiredMs=15
        elseif change=="hold-unconfirmed" then a.imageHold.acquiredMs=nil
        elseif change=="unchecked-time" then a.imageCheckedMs=nil
        elseif change=="failed-collection" then launcher.result="fail"
        elseif change=="unreleased-collection" then launcher.released=nil
        elseif change=="missing-reviewed-pins" then state.reviewedPins=nil
        elseif change=="reviewed-commit" then reviewedPins.Commit=string.rep("e",40)
        elseif change=="reviewed-source" then reviewedPins.SourceSha256=other
        elseif change=="reviewed-stage" then reviewedPins.StageManifestSha256=other
        elseif change=="reviewed-compact" then reviewedPins.CompactRolePublicationSha256=other
        elseif change=="reviewed-artifact" then reviewedPins.ArtifactSha256.worker=other
        elseif change=="embedded-commit" then plan.Commit=string.rep("e",40)
        elseif change=="embedded-artifact" then
            plan.ArtifactSha256=table.copy(artifacts)
            plan.ArtifactSha256.module=other
        elseif change=="matching-embedded" then plan.Commit,plan.ArtifactSha256=commit,table.copy(artifacts)
        elseif change=="compact" then
            -- A compact publication is outside the held set, so it has no hold.
            launcher.compactRolePublicationSha256,reviewedPins.CompactRolePublicationSha256=compactPin,compactPin
            launcher.roleInputHold={status="unavailable"}
            for _,row in ipairs(launcher.processes) do row.imageHold=nil end
        end
        return early.verify(state,src,function(leaf) return stdout[leaf],#stdout[leaf] end)
    end
    local roles=role_case().Roles
    assert(roles.A.ScriptWitness.Sha256==sha and roles.A.Attempt==1 and roles.A.CheckedRole=="A" and
        roles.A.CheckedAttempt==1 and roles.B.ScriptWitness==nil)
    for _,change in ipairs({"attempt","image","script","capture","failed","missing-terminal"}) do
        refused(function() role_case(change) end,"original closed attempt")
    end
    refused(function() role_case("wrong-stdout-pin") end,"captured log differs")
    refused(function() role_case("wrong-stdout-extent") end,"original stdout extent differs")
    for _,change in ipairs({"missing-checked-role","wrong-checked-role"}) do
        refused(function() role_case(change) end,"missing or mismatched EarlyMovement checked role")
    end
    for _,change in ipairs({"missing-checked-attempt","wrong-checked-attempt","string-checked-attempt"}) do
        refused(function() role_case(change) end,"missing or mismatched EarlyMovement checked attempt")
    end
    for _,change in ipairs({"missing-hold","refused-hold"}) do
        refused(function() role_case(change) end,"missing or refused original role image hold")
    end
    refused(function() role_case("unavailable-hold") end,"role input hold unavailable")
    for _,change in ipairs({"hold-image","hold-pid"}) do
        refused(function() role_case(change) end,"names another image or process")
    end
    for _,change in ipairs({"hold-after-check","hold-lost-before-check","hold-unconfirmed","unchecked-time"}) do
        refused(function() role_case(change) end,"does not cover check through acquisition")
    end
    for _,change in ipairs({"failed-collection","unreleased-collection"}) do
        refused(function() role_case(change) end,"not a successful released collection")
    end

    assert(role_case("matching-embedded").Roles.A.CheckedImageSha256==other)
    refused(function() role_case("compact") end,"role input hold unavailable")
    local conflictingPins="missing or conflicting original EarlyMovement pins"
    for _,change in ipairs({"missing-reviewed-pins","reviewed-source","reviewed-stage","reviewed-compact","embedded-commit"}) do
        refused(function() role_case(change) end,conflictingPins)
    end
    refused(function() role_case("reviewed-commit") end,"missing matching EarlyMovement source and stage lineage")
    for _,change in ipairs({"reviewed-artifact","embedded-artifact"}) do
        refused(function() role_case(change) end,"EarlyMovement artifact pins differ from the original stage or materialized plan")
    end

    local function worker_case(change)
        local worker={identity=77,pid=71,hostPid=61,incarnation=1,stop="Clean",exit=0,lifetime={sha256=sha}}
        local state={data=data,launcher={artifacts={module=sha},workers=data.array({worker})},
            records={Host={pid=61}},logSha256={["worker.log"]=sha}}
        local ready={kind="workerReady",workerPid=71,incarnation=1,sequence=2,instanceId="42",loadedModuleSha256=sha}
        local call={kind="worker",workerPid=71,incarnation=1,sequence=3,tick=5,requestTick=5,requestId=8,
            returnedRequestId=8,returnedIncarnation=1,outcome="reply"}
        local accepted={kind="validatedWorkerReply",incarnation=1,sequence=4,tick=5,requestId=8,direction=1,contactAck=false}
        local stop={kind="workerShutdown",workerPid=71,incarnation=1,sequence=5,clean=true}
        local completion={kind="worker_completion",schemaVersion=1,pid=71,incarnation=1,sequence=1,
            requestTick=5,requestId="8",outcome="reply",instanceId="42",loadedModuleSha256=sha:lower(),direction=1,contactAck=0}
        local footer={kind="worker_footer",schemaVersion=1,pid=71,incarnation=1,complete=true,
            attemptedRecords=1,writtenRecords=1,droppedRecords=0}
        local journal={rows={ready,call,accepted,stop}}
        if change=="missing-ready" then table.remove(journal.rows,1)
        elseif change=="late-ready" then ready.sequence=4
        elseif change=="duplicate-ready" then table.insert(journal.rows,ready)
        elseif change=="wrong-instance" then completion.instanceId="43"
        elseif change=="wrong-digest" then completion.loadedModuleSha256=other:lower()
        elseif change=="wrong-accepted-module" then ready.loadedModuleSha256=other
        elseif change=="missing-completion-module" then completion.loadedModuleSha256=nil
        elseif change=="wrong-incarnation" then completion.incarnation=2
        elseif change=="wrong-pid" then completion.pid=72
        elseif change=="no-validation" then table.remove(journal.rows,3)
        elseif change=="wrong-direction" then completion.direction=-1
        elseif change=="wrong-ack" then completion.contactAck=1
        elseif change=="unknown-outcome" then completion.outcome,completion.instanceId,completion.loadedModuleSha256="other",nil,nil
        elseif change=="failed-prefix" then footer.complete=false
        elseif change=="foreign-lifetime" then worker.hostPid=62 end
        return early.worker_loaded(state,journal,src,function(leaf)
            assert(leaf=="worker.log")
            return json.encode(completion,{pure=true}).."\n"..json.encode(footer,{pure=true}).."\n"
        end)
    end
    local worker=worker_case()[1]
    assert(worker.InstanceId=="42" and worker.LoadedModuleSha256==sha and
        worker.CompletionSequence==1 and worker.ExchangeSequence==3 and worker.ValidationSequence==4)
    refused(function() worker_case("missing-ready") end,"missing or mismatched accepted")
    refused(function() worker_case("late-ready") end,"differs from the original Host exchange")
    refused(function() worker_case("duplicate-ready") end,"duplicate EarlyMovement Host worker")
    refused(function() worker_case("wrong-instance") end,"different instance or module")
    refused(function() worker_case("wrong-digest") end,"different instance or module")
    refused(function() worker_case("wrong-accepted-module") end,"missing or mismatched accepted")
    refused(function() worker_case("missing-completion-module") end,"different instance or module")
    refused(function() worker_case("wrong-incarnation") end,"wrong or duplicate")
    refused(function() worker_case("wrong-pid") end,"wrong or duplicate")
    refused(function() worker_case("no-validation") end,"matching original")
    refused(function() worker_case("wrong-direction") end,"differs from the original Host exchange")
    refused(function() worker_case("wrong-ack") end,"differs from the original Host exchange")
    refused(function() worker_case("unknown-outcome") end,"failed worker completion")
    refused(function() worker_case("failed-prefix") end,"incomplete EarlyMovement")
    refused(function() worker_case("foreign-lifetime") end,"wrong EarlyMovement worker lifetime")

    local paired=import("early_paired",opts)
    local function pair_case(change)
        local root=path.join("paired-fixture","original")
        local logs=path.join("paired-fixture","retained")
        local steps={}
        local function start(role) steps[#steps+1]={Action="Start",Role=role} end
        local function wait(role,signal) steps[#steps+1]={Action="Wait",Role=role,Signal=signal} end
        start("Host")
        wait("Host","host-ready")
        start("A")
        wait("A","a-baseline")
        wait("A","a-entry")
        wait("A","a-held-inside")
        wait("A","a-exit")
        start("B")
        wait("B","b-first-join")
        local function cold(n)
            return {attempt=1,controllerEnteredMs=n,requestEnteredMs=n+1,requestReturnedMs=n+2,
                processStartEnteredMs=n+3,processStartReturnedMs=n+4,runningObservedMs=n+5,
                startedReturnedMs=n+6,controllerReturnedMs=n+7}
        end
        local function boundary(n) return {enteredMs=n,returnedMs=n+1,verifiedMs=n+2} end
        local release={A=boundary(50),B=boundary(70)}
        if change=="release-order" then release.A,release.B=release.B,release.A end
        local timing={clock="xmake-os.mclock-ms",deadlineMs=90,firstClientRequestedMs=19,
            roleStarts={Host=cold(10),A=cold(20),B=cold(30)},
            pairedReadiness={ready=boundary(40),release=release}}
        local pins,phases,signals={},data.array(),{}
        local state={data=data,launcher={pairedReadinessVersion=1,anchorTick=1000,sessionId=100,earlyStartup=timing,
                logSha256=pins,phases=phases},
            plan={BeforeB="a-exit",AnchorTick=1000,Steps=steps,Signals=signals},
            paths={Launcher=path.join(root,"launcher.json")},logs=logs,files={},logSha256=pins,records={}}
        local journal={admissions={
                [1]={player=7,peer=31,tick=1001,sequence=5},
                [2]={player=8,peer=32,tick=1184,sequence=45}},
            commits={},published={}}
        if change=="early-b-admission" then journal.admissions[2].sequence=39 end
        local raw,clientLogs,traces={},{},{}
        local function encode(row) return json.encode(row,{pure=true}) end
        local function native(role,key,row)
            local file=path.join(root,role,key..".json")
            raw[file]=encode(row)
            return src.digest(raw[file])
        end
        local function client(role,stem,identity,pid,epoch)
            local trace=stem..".trace.jsonl"
            local capture=string.rep(role=="A" and "a" or "b",32)
            local notice="v1 100 100 "..role.." 1 "..identity.." "..pid
            local streams=data.array({{name="stdout",state="closed",bytes=0},{name="stderr",state="closed",bytes=0}})
            local row={role=role,identity=identity,pid=pid,capture=capture,trace=trace,log=stem..".log",
                baselineEpoch=epoch,postStopJobEmpty=true,streams=streams}
            row.runningSha256=native(role,"running",{schema=1,pid=pid,capture=capture})
            row.exitSha256=native(role,"exit",{schema=1,pid=pid,capture=capture,code=0})
            for _,suffix in ipairs({".ready",".release",".connecting"}) do
                local leaf=trace..suffix
                if not (change=="missing-marker" and role=="A" and suffix==".ready") then
                    pins[leaf]=src.digest(notice)
                    raw[path.join(root,role..".trace.jsonl"..suffix)]=notice
                    raw[path.join(logs,leaf)]=notice
                    if change=="swapped-marker" and role=="A" and suffix==".release" then
                        -- Reseal the wrong role bytes so the identity check must refuse them.
                        local wrong="v1 100 100 B 1 103 63"
                        pins[leaf]=src.digest(wrong)
                        raw[path.join(root,role..".trace.jsonl"..suffix)]=wrong
                        raw[path.join(logs,leaf)]=wrong
                    end
                end
            end
            traces[trace]=table.concat({
                encode({kind="capture",schemaVersion=1,role="client",process=identity,runId=100,sessionId=100}),
                encode({kind="frame",sequence=1}),
                encode({kind="end",attempted=1,written=1,droppedRecords=0})
            },"\n").."\n"
            pins[trace]=src.digest(traces[trace])
            state.records[role],clientLogs[role]=row,{}
        end
        client("A","client-a",102,62,1)
        client("B","client-b",103,63,2)
        local function checkpoint(role,name,tick,cutoff,x,hits,sequence)
            local row=state.records[role]
            local log=clientLogs[role]
            local epoch=row.baselineEpoch
            local baseline=cutoff~=nil
            local owner=name=="a-baseline" and json.purenull or 7
            log[#log+1]=string.format("client_observation local_us=1 epoch=%d tick=%d body_id=51 "..
                "position_mm=[%d, 0, 0] owner=%s revision=1 contacts=%d baseline=%s",
                epoch,tick,x,owner==7 and "Some(7)" or "None",hits,tostring(baseline))
            phases[#phases+1]={signal=name,role=role,attempt=1,process=row.identity,log=row.log,
                line=#log,tick=tick,epoch=epoch}
            signals[name]={SourceRole=role,Kind=baseline and "FirstBaseline" or "ConfirmedTick",
                ByTick=cutoff,Tick=not baseline and tick or nil}
            if baseline then
                log[#log+1]=string.format("client_view phase=movement local_us=2 epoch=%d tick=%d body_id=51",epoch,tick)
            end
            local snapshot={bodyId=51,owner=owner,contacts=hits,revision=1,positionMm={x,0,0}}
            journal.commits[tick-1]={sequence=sequence-1}
            journal.commits[tick]={sequence=sequence+1,snapshot=snapshot}
            local key=journal.admissions[epoch].peer.."/"..epoch.."/"..tick
            journal.published[key]={sequence=sequence,state=snapshot}
        end
        checkpoint("A","a-baseline",1020,1020,-100,0,10)
        checkpoint("A","a-entry",1084,nil,10,1,20)
        checkpoint("A","a-held-inside",1144,nil,10,1,30)
        journal.commits[1165]={sequence=31}
        for tick=1166,1168 do
            local x=80+(tick-1166)*10
            local sequence=32+(tick-1166)*2
            local snapshot={bodyId=51,owner=7,contacts=1,revision=1,positionMm={x,0,0}}
            journal.commits[tick]={sequence=sequence+1,snapshot=snapshot,snapshotStatus="observed",
                beforeXMm=x-10,afterXMm=x,committedDirection=1,began=false,
                ended=tick==(change=="shifted-sensor-exit" and 1168 or 1167),overlapping=tick==1166}
            journal.published["31/1/"..tick]={sequence=sequence,state=snapshot}
        end
        if change=="missing-sensor-exit" then journal.commits[1167]=nil end
        if change=="unordered-sensor-publication" then journal.published["31/1/1167"].sequence=37 end
        checkpoint("A","a-exit",1184,nil,100,1,40)
        checkpoint("B","b-first-join",change=="late-b" and 1785 or 1784,1784,100,1,50)
        local reader={positive=src.positive,pin=src.pin,lines=src.lines,header=src.header,client=src.client,
            basename=src.basename}
        function reader.read(file,pin,header,limit)
            local bytes=assert(raw[file],"missing fixture source "..file)
            assert(not header and #bytes<=limit and src.digest(bytes)==pin,"wrong fixture source receipt "..file)
            return bytes
        end
        local result=paired.begin(state,reader)
        for _,role in ipairs({"A","B"}) do
            local row=state.records[role]
            local text=table.concat(clientLogs[role],"\n").."\n"
            row.streams[1].bytes=#text
            row.terminal_sha256=native(role,"terminal",{schema=1,pid=row.pid,code=0,cancelled=false,timed_out=false,
                cleanup_failed=false,post_stop_job_empty=true,
                capture_status={schema=1,pid=row.pid,capture=row.capture,final=true,streams=row.streams}})
            paired.client(state,reader,row,text,function(leaf)
                return assert(traces[leaf])
            end)
        end
        paired.authority(state,journal,reader)
        return result
    end
    local pair=pair_case()
    assert(pair.Ready.VerifiedMs==42 and pair.Release.A.EnteredMs==50 and pair.Release.B.EnteredMs==70 and
           pair.A.Markers.ready~=pair.B.Markers.ready and pair.A.FirstTick==1020 and pair.B.FirstTick==1784 and
           pair.A.CommitSequence==11 and pair.B.AdmissionSequence==45 and pair.B.CommitSequence==51)
    refused(function() pair_case("missing-marker") end,"missing or repeated paired source")
    refused(function() pair_case("swapped-marker") end,"wrong paired marker bytes")
    refused(function() pair_case("release-order") end,"late or reversed paired boundary")
    refused(function() pair_case("early-b-admission") end,"B activated before original A exit")
    refused(function() pair_case("late-b") end,"missing or incorrect paired checkpoint b-first-join")
    refused(function() pair_case("shifted-sensor-exit") end,"missing or incorrect paired sensor exit at +167")
    refused(function() pair_case("missing-sensor-exit") end,"missing or incorrect paired sensor exit at +167")
    refused(function() pair_case("unordered-sensor-publication") end,"missing or unordered paired sensor publication at +167")
    return controls
end
