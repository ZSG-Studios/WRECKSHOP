-- Offline synthetic controls only. These rows are never live evidence.
local protected_call=import("lib.lua.pcall",{anonymous=true})
local function fixture(kind)
    local host=kind=="HostReady" or kind=="HostTick"
    local role=host and "Host" or "A"
    local source=host and kind=="HostTick" and "synthetic/authority.jsonl" or "synthetic/stdout.log"
    local signal={Kind=kind=="HostTick" and "ConfirmedTick" or kind,SourceRole=role,Attempt=1}
    if kind=="FirstBaseline" then signal.ByTick=20 elseif signal.Kind=="ConfirmedTick" then signal.Tick=10 end
    local request={name="synthetic-boundary",role=role,attempt=1,pid=20,capture=string.rep("A",32),
        run=1,session=2,identity=3,now=10,deadline=100,afterLine=0,source=source}
    request.signals={[request.name]=signal}
    local row={line=3,tick=10,epoch="4",baseline=kind=="FirstBaseline",process=3,
        originalRef=source..":3",originalRaw="synthetic original row"}
    local record={run=1,session=2,identity=3,role=role,attempt=1,pid=20,native_capture=request.capture,
        stdout=source,authority=source,baselineEpoch="4"}
    record.capture_header={kind="capture",schemaVersion=1,role="client",runId=1,sessionId=2,process=3}
    record.authority_header={kind="authorityCapture",schemaVersion=1,runId=1,sessionId=2,process=3}
    if kind=="HostReady" then record.online=row end
    if kind=="HostTick" then row.kind="laneCommit";row.sequence=2;row.snapshotStatus="observed";row.snapshot={} end
    local retained={observation=row,originalRef=row.originalRef,sha256=string.rep("D",64),source=source,
        rows={{line=2,tick=9,epoch="4",baseline=kind=="ConfirmedTick",process=3},row}}
    for _,key in ipairs({"name","role","attempt","pid","capture","run","session","identity"}) do retained[key]=request[key] end
    return {request=request,record=record,signal=signal,row=row,retained=retained}
end
local function invoke(project,f)
    return project(f.request,f.record,f.signal,f.row,f.retained)
end
local negatives={
    {"role","FirstBaseline","Crossed original barrier source",function(f) f.record.role="B" end},
    {"attempt","FirstBaseline","Crossed original barrier source",function(f) f.record.attempt=2 end},
    {"pid","FirstBaseline","Crossed original barrier source",function(f) f.record.pid=21 end},
    {"native-capture","FirstBaseline","Crossed original barrier source",function(f) f.record.native_capture=string.rep("B",32) end},
    {"run","FirstBaseline","Crossed original barrier source",function(f) f.record.run=9 end},
    {"session","FirstBaseline","Crossed original barrier source",function(f) f.record.session=9 end},
    {"process","FirstBaseline","Crossed original barrier source",function(f) f.record.identity=9 end},
    {"plan-entry","FirstBaseline","Barrier signal is not the original named plan entry",function(f) f.request.signals={} end},
    {"retained-role","FirstBaseline","Retained barrier identity differs: role",function(f) f.retained.role="B" end},
    {"missing-raw","FirstBaseline","Missing retained original barrier observation",function(f) f.row.originalRaw=nil end},
    {"missing-ref","FirstBaseline","Missing retained original barrier observation",function(f) f.row.originalRef=nil end},
    {"bad-digest","FirstBaseline","Missing retained original barrier observation",function(f) f.retained.sha256=string.rep("d",64) end},
    {"different-object","FirstBaseline","Missing retained original barrier observation",function(f) f.retained.observation={} end},
    {"epoch","ConfirmedTick","Original baseline epoch changed",function(f) f.record.baselineEpoch="5" end},
    {"typed-epoch","FirstBaseline","Missing lossless original baseline epoch",function(f) f.row.epoch=4 end},
    {"source-fence","FirstBaseline","Original barrier chronology differs",function(f) f.request.afterLine=3 end},
    {"row-order","FirstBaseline","Original client chronology differs",function(f) f.retained.rows[1].line=3 end},
    {"prior-cutoff","FirstBaseline","Original client passed registered cutoff",function(f) f.retained.rows[1].tick=21 end},
    {"late-baseline","FirstBaseline","Original client passed registered cutoff",function(f) f.row.tick=21 end},
    {"skipped-baseline","FirstBaseline","Skipped original first matching observation",function(f) f.retained.rows[1].baseline=true end},
    {"wrong-reference","FirstBaseline","Original barrier source reference differs",function(f)
        f.row.originalRef="synthetic/other.log:3";f.retained.originalRef=f.row.originalRef
    end},
    {"deadline","FirstBaseline","Missing original deadline or chronology fence",function(f) f.request.now=100 end},
    {"host-snapshot","HostTick","Missing original Host commit",function(f) f.row.snapshot=false end},
    {"client-header","FirstBaseline","Missing original client capture binding",function(f) f.record.capture_header.process=9 end},
    {"specialised","FirstBaseline","Barrier requires independent specialised evidence",function(f)
        f.request.name="replacement-attempt";f.request.signals={[f.request.name]=f.signal};f.retained.name=f.request.name
    end},
    {"unsupported-signal","FirstBaseline","Unsupported public barrier signal",function(f) f.signal.Kind="Unsupported" end},
}
function check(ctx,spec)
    assert(spec.id=="barrier-evidence" and spec.positive==4 and spec.negative==26,
        "Barrier evidence case expectation differs")
    local project=import("tools.pipeline.domains.daybreak.barrier_evidence",{rootdir=ctx.root,anonymous=true}).project
    local positive=0
    for _,kind in ipairs({"HostReady","FirstBaseline","ConfirmedTick","HostTick"}) do
        local f=fixture(kind)
        local proof=invoke(project,f)
        local count=0
        for key,value in pairs(proof) do
            count=count+1
            assert(value==(key=="sha256" and f.retained.sha256 or f.request[key]),"Changed projected proof field")
        end
        assert(count==6 and proof.sha256==f.retained.sha256,"Missing exact projected proof")
        positive=positive+1
    end
    local negative=0
    for _,control in ipairs(negatives) do
        assert(not ctx.cancelled(),"Cancelled offline barrier controls")
        local f=fixture(control[2]);control[4](f)
        local ok,reason=protected_call(function() return invoke(project,f) end)
        assert(not ok and tostring(reason):find(control[3],1,true),"Wrong barrier refusal: "..control[1])
        negative=negative+1
    end
    assert(positive==spec.positive and negative==spec.negative,"Barrier evidence control count differs")
    return true
end
