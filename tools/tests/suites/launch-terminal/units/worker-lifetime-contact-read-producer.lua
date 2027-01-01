-- Offline: the ContactDenial read producer runs on synthetic originals (WS-106).
-- One complete set passes. A set without the denial read, or without the
-- restoration read, is refused before anything is published. The records are
-- made here, so this proves no game behaviour.
local ANCHOR,PID,INCARNATION,BODY=1000,4242,1,17
local MISSING="both original native contact projection results required"

function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local producer=import("tools.pipeline.domains.daybreak.contact_reads",opt)
    local json=import("core.base.json",{anonymous=true})
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local root=path.join(ctx.root,".data/tmp/contact-reads-"..hash.uuid4():gsub("-",""))

    -- `kept` names the reads that the Host stdout holds.
    local function originals(name,kept)
        local work=path.join(root,name)
        local directory=path.join(work,"Host")
        os.mkdir(directory)
        local authority=path.join(work,"authority.jsonl")
        local stdout=path.join(directory,"stdout.log")
        local worker_log=path.join(work,"worker.log")
        io.writefile(authority,"synthetic authority\n",{encoding="binary"})

        local journal,commits={},{}
        local function add(row)
            row.sequence=#journal+1
            row.originalRef=authority..":"..(row.sequence+1)
            row.originalRaw="synthetic "..row.kind
            table.insert(journal,row)
            return row
        end
        add({kind="workerReady",incarnation=INCARNATION,workerPid=PID})
        local lines,completions={"synthetic Host output"},{}
        for index,read in ipairs({{name="denied",offset=63,mask=3,bit=0},{name="granted",offset=102,mask=7,bit=1}}) do
            local tick,request=ANCHOR+read.offset,100+index
            commits[tick]=add({kind="laneCommit",began=true,snapshotStatus="observed",snapshot={bodyId=BODY}})
            add({kind="worker",requestId=request,incarnation=INCARNATION,tick=tick+1,requestTick=tick+1,workerPid=PID,
                outcome="reply",failure=json.purenull,returnedRequestId=request,returnedIncarnation=INCARNATION})
            add({kind="validatedWorkerReply",requestId=request,incarnation=INCARNATION,tick=tick+1,
                contactAck=read.bit==1,direction=1,
                contact=read.bit==1 and {beginTick=tick,bodyId=BODY,cueId=9} or json.purenull})
            if kept[read.name] then
                table.insert(lines,"contact_read_result_v1 "..json.encode({schemaVersion=1,
                    kind="nativeContactProjection",provenance="native-input-gate-and-validated-guest-response",
                    run=11,session=12,hostProcess=13,beginTick=tick,bodyId=BODY,tick=tick+1,requestId=request,
                    incarnation=INCARNATION,instance=1,workerSession=INCARNATION,workerPid=PID,peer=21,player=22,
                    epoch=23,owner=24,generation=1,effectiveMask=read.mask,requestContact=read.bit,
                    contactAck=read.bit,outcome=read.name}))
            end
            table.insert(completions,json.encode({schemaVersion=1,kind="worker_completion",incarnation=INCARNATION,
                pid=PID,sequence=index,requestId=tostring(request),outcome="reply",requestTick=tick+1,
                requestContact=read.bit,contactAck=read.bit,direction=1}))
        end
        add({kind="workerShutdown",incarnation=INCARNATION,workerPid=PID,clean=true})
        table.insert(completions,json.encode({schemaVersion=1,kind="worker_footer",incarnation=INCARNATION,pid=PID,
            complete=true,droppedRecords=0,writtenRecords=2,attemptedRecords=2}))
        io.writefile(stdout,table.concat(lines,"\n").."\n",{encoding="binary"})
        io.writefile(worker_log,table.concat(completions,"\n").."\n",{encoding="binary"})

        local anchor={RunId="unit-run",AnchorTick=ANCHOR,HostObservationRef="unit-host"}
        local published={}
        local owner={
            obs={data=data,journal=journal,commits=commits,admissions={[23]={peer=21,player=22,epoch=23}}},
            records={
                A={baselineEpoch=23},
                Host={role="Host",authority=authority,authority_header=true,authority_end=true,stop_mode="Clean",
                    identity=13,run=11,session=12,source_file=authority,sourceSha256=hash.sha256(authority):upper(),
                    stdout=stdout,stdoutSha256=hash.sha256(stdout):upper(),workerLog=worker_log,directory=directory}},
            selection={Mode="ContactDenial",RunId="unit-run",Run=11,Session=12,HostProcess=13,PlayerA=22},
            scenario={Anchor=anchor,Plan={AnchorTick=ANCHOR,HostObservationRef="unit-host"}}}
        local function publish(leaf,value)
            table.insert(published,{leaf=leaf,value=value})
            return {Path=path.join(work,leaf),Sha256=string.rep(tostring(#published),64)}
        end
        return owner,publish,published
    end

    local owner,publish,published=originals("complete",{denied=true,granted=true})
    local result=producer.collect(owner,publish)
    assert(#published==3 and published[1].leaf=="contact-denied-read.json" and
        published[2].leaf=="contact-restored-read.json" and published[3].leaf=="contact-read-evidence.json",
        "complete originals did not publish both reads and their evidence")
    assert(published[1].value.Outcome=="denied" and published[2].value.Outcome=="granted","read outcomes differ")
    local evidence=published[3].value
    assert(result.Path:endswith("contact-read-evidence.json") and evidence.DeniedBeginRef=="authority:2" and
        evidence.RestoredBeginRef=="authority:5" and evidence.DeniedReadRef~=evidence.RestoredReadRef,
        "evidence does not bind the two distinct reads")

    for _,case in ipairs({{name="no-denial",kept={granted=true}},{name="no-restoration",kept={denied=true}}}) do
        local owner,publish,published=originals(case.name,case.kept)
        local ok,problem=pcall(producer.collect,owner,publish)
        assert(not ok and tostring(problem):find(MISSING,1,true),case.name..": wrong refusal: "..tostring(problem))
        assert(#published==0,case.name..": published before refusing")
    end
    os.rm(root)
    return true
end
