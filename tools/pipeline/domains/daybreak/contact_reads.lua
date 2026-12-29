-- Native game input projection plus the actual validated guest response.
-- This is not a guest-invoked read import, API error or independent review.
local json=import("core.base.json",{anonymous=true})
local src=import("sources",{rootdir=path.join(os.scriptdir(),"../gameplay/session"),anonymous=true})
local function decimal(value,zero)
    local raw
    if type(value)=="number" then
        assert(value>=0 and value<=9007199254740991 and value%1==0,"imprecise original contact-read number")
        raw=string.format("%.0f",value)
    elseif type(value)=="table" then raw=value[false] end
    assert(type(raw)=="string" and (raw=="0" or raw:match("^[1-9]%d*$")) and
        (#raw<20 or #raw==20 and raw<="18446744073709551615") and (zero or raw~="0"),
        "invalid original contact-read numeric identity")
    return raw
end
local function same(a,b,zero) return decimal(a,zero)==decimal(b,zero) end
local function one(rows,match,label)
    local found
    for _,row in pairs(rows) do if match(row) then assert(not found,"ambiguous original "..label);found=row end end
    return assert(found,"missing original "..label)
end
local function record(host,obs,row,kind)
    assert(row.kind==kind and type(row.sequence)=="number" and obs.journal[row.sequence]==row and
        row.originalRef==host.authority..":"..(row.sequence+1) and type(row.originalRaw)=="string",
        "contact-read authority source is not the retained original")
    return {Path=host.authority,Sha256=host.sourceSha256,Ref=row.originalRef,Line=row.sequence+1,Raw=row.originalRaw,Record=row}
end
local function closed(file,pin,visit)
    local raw,sha=src.read(file,pin,false,67108864)
    assert(raw:sub(-1)=="\n","incomplete original contact-read stream")
    local n=0
    for line in raw:gmatch("([^\n]*)\n") do
        n=n+1;line=line:gsub("\r$","")
        assert(#line>0 and #line<=65536 and not line:find("[\r%z]"),"malformed original contact-read line")
        visit(line,n,file..":"..n,sha)
    end
    return sha,n
end
local event_fields={schemaVersion=true,kind=true,provenance=true,run=true,session=true,hostProcess=true,
    beginTick=true,bodyId=true,tick=true,requestId=true,incarnation=true,instance=true,workerSession=true,
    workerPid=true,peer=true,player=true,epoch=true,owner=true,generation=true,effectiveMask=true,
    requestContact=true,contactAck=true,outcome=true}
local function event_shape(data,row)
    assert(data.is_object(row),"original contact projection is not an object")
    for key in pairs(row) do assert(event_fields[key],"unexpected native contact projection field") end
    for key in pairs(event_fields) do assert(row[key]~=nil,"missing native contact projection field") end
    assert(row.schemaVersion==1 and row.kind=="nativeContactProjection" and
        row.provenance=="native-input-gate-and-validated-guest-response","native contact projection provenance differs")
    for _,key in ipairs({"run","session","hostProcess","beginTick","bodyId","tick","requestId","incarnation",
        "instance","workerSession","workerPid","peer","player","epoch","owner","generation"}) do decimal(row[key]) end
    assert(type(row.effectiveMask)=="number" and row.effectiveMask%1==0 and row.effectiveMask>=0 and row.effectiveMask<=7 and
        (row.requestContact==0 or row.requestContact==1) and (row.contactAck==0 or row.contactAck==1),
        "native contact projection mask or numeric guest bits differ")
end

function collect(owner,publish)
    local obs,records,selection,scenario=assert(owner.obs),assert(owner.records),assert(owner.selection),assert(owner.scenario)
    local anchor=assert(owner.anchor or scenario.Anchor,"original ContactDenial anchor unavailable")
    local host=assert(records.Host);local data=assert(obs.data)
    assert(type(publish)=="function" and selection.Mode=="ContactDenial" and host.role=="Host" and
        host.authority_header and host.authority_end and host.stop_mode=="Clean" and
        same(host.identity,selection.HostProcess) and same(host.run,selection.Run) and same(host.session,selection.Session) and
        anchor.RunId==selection.RunId and scenario.Plan.AnchorTick==anchor.AnchorTick and
        anchor.HostObservationRef==scenario.Plan.HostObservationRef,
        "original closed ContactDenial read context missing")
    assert(host.source_file==host.authority and hash.sha256(host.authority):upper()==host.sourceSha256,
        "original contact-read authority bytes changed")
    local original=assert(records.A);local admission=assert(obs.admissions[original.baselineEpoch],"original A native admission missing")
    local events={};local stdout_sha=closed(host.stdout,host.stdoutSha256,function(line,n,ref,sha)
        if line:find("contact_read_result_v1",1,true)==1 then
            local payload=line:match("^contact_read_result_v1 (.+)$")
            assert(payload,"malformed original native contact projection")
            local row=data.decode(payload,"native contact read result");event_shape(data,row)
            assert(same(row.run,selection.Run) and same(row.session,selection.Session) and same(row.hostProcess,host.identity),
                "native contact projection belongs to another original Host")
            assert(row.beginTick==anchor.AnchorTick+63 or row.beginTick==anchor.AnchorTick+102,"unselected original contact begin")
            assert(not events[row.beginTick],"duplicate native contact begin result")
            events[row.beginTick]={Path=host.stdout,Sha256=sha,Ref=ref,Line=n,Raw=line,Record=row}
        end
    end)
    local event_count=0;for _ in pairs(events) do event_count=event_count+1 end
    assert(event_count==2,"both original native contact projection results required")
    local workers={};local sources={{Path=host.stdout,Sha256=stdout_sha},{Path=host.authority,Sha256=host.sourceSha256}}
    local function worker(inc,pid)
        local key=decimal(inc);local cached=workers[key]
        if cached then assert(same(cached.pid,pid),"original worker incarnation changed process");return cached end
        local ready=one(obs.journal,function(r) return r.kind=="workerReady" and same(r.incarnation,inc) end,"contact worker readiness")
        local shutdown=one(obs.journal,function(r) return r.kind=="workerShutdown" and same(r.incarnation,inc) end,"contact worker shutdown")
        assert(same(ready.workerPid,pid) and same(shutdown.workerPid,pid) and shutdown.clean==true and shutdown.sequence>ready.sequence,
            "original contact worker did not close cleanly")
        assert(host.workerLog==path.join(path.directory(host.directory),"worker.log"),"original contact worker log base differs")
        local file=key=="1" and host.workerLog or host.workerLog..".incarnation-"..key
        local found,footer,footer_source={},nil,nil;local count=0
        local sha=closed(file,nil,function(line,n,ref,pin)
            local row=data.decode(line,"original contact worker completion")
            assert(data.is_object(row) and row.schemaVersion==1 and same(row.incarnation,inc) and same(row.pid,pid),
                "contact worker source belongs to another original")
            local item={Path=file,Sha256=pin,Ref=ref,Line=n,Raw=line,Record=row}
            if row.kind=="worker_footer" then assert(not footer,"duplicate contact worker footer");footer=row;footer_source=item
            else
                assert(not footer and row.kind=="worker_completion" and row.sequence==n,"original contact worker sequence differs")
                assert(type(row.requestId)=="string" and row.requestId:match("^[1-9]%d*$") and
                    #row.requestId<=20 and (#row.requestId<20 or row.requestId<="18446744073709551615"),
                    "original worker request ID is not a canonical decimal string")
                assert(not found[row.requestId],"original worker request reused")
                found[row.requestId]=item;count=count+1
            end
        end)
        assert(footer and footer.complete==true and footer.droppedRecords==0 and
            footer.writtenRecords==count and footer.attemptedRecords==count,"contact worker footer incomplete")
        local result={pid=pid,rows=found,ready=record(host,obs,ready,"workerReady"),
            shutdown=record(host,obs,shutdown,"workerShutdown"),footer=footer_source}
        workers[key]=result;sources[#sources+1]={Path=file,Sha256=sha};return result
    end
    local refs={};local body;local used={}
    for i,offset in ipairs({63,102}) do
        local native=assert(events[anchor.AnchorTick+offset]);local event=native.Record
        local begin=assert(obs.commits[event.beginTick],"original physical contact begin missing")
        assert(begin.began==true and begin.snapshotStatus=="observed" and begin.snapshot and
            same(begin.snapshot.bodyId,event.bodyId) and event.tick==event.beginTick+1 and
            same(event.peer,admission.peer) and same(event.player,admission.player) and same(event.epoch,admission.epoch) and
            same(event.player,selection.PlayerA) and same(event.workerSession,event.incarnation),
            "native contact read is not the original prepared actor and physical begin")
        assert(not body or same(body,event.bodyId),"original denied/restored contact body changed");body=event.bodyId
        local denied=i==1
        assert(event.outcome==(denied and "denied" or "granted") and
            (event.effectiveMask>=4)==(not denied) and event.requestContact==(denied and 0 or 1) and event.contactAck==(denied and 0 or 1),
            "native contact projection does not report its actual selected mask and guest response")
        local exchange=one(obs.journal,function(r) return r.kind=="worker" and same(r.requestId,event.requestId) and
            same(r.incarnation,event.incarnation) end,"contact worker exchange")
        local validated=one(obs.journal,function(r) return r.kind=="validatedWorkerReply" and same(r.requestId,event.requestId) and
            same(r.incarnation,event.incarnation) end,"contact validated guest response")
        assert(exchange.tick==event.tick and exchange.requestTick==event.tick and same(exchange.workerPid,event.workerPid) and
            exchange.outcome=="reply" and exchange.failure==json.purenull and same(exchange.returnedRequestId,event.requestId) and
            same(exchange.returnedIncarnation,event.incarnation) and validated.tick==event.tick and
            begin.sequence<exchange.sequence and validated.sequence>exchange.sequence and validated.contactAck==(event.contactAck==1),
            "native contact result differs from its exact original exchange/validated response")
        if denied then assert(validated.contact==json.purenull,"denied projection carried native contact lineage")
        else assert(data.is_object(validated.contact) and validated.contact.beginTick==event.beginTick and
            same(validated.contact.bodyId,event.bodyId) and decimal(validated.contact.cueId),"restored contact lineage differs") end
        local log=worker(event.incarnation,event.workerPid);local request=decimal(event.requestId)
        local completion=assert(log.rows[request],"contact worker completion missing")
        local reply=completion.Record
        assert(reply.outcome=="reply" and reply.requestTick==event.tick and reply.requestContact==event.requestContact and
            reply.contactAck==event.contactAck and reply.direction==validated.direction and exchange.sequence>log.ready.Record.sequence and
            log.shutdown.Record.sequence>validated.sequence,"original guest completion/closure differs")
        local key=decimal(event.incarnation).."/"..request
        assert(not used[key],"denied and restored contact reads alias one prepared request");used[key]=true
        local value={SchemaVersion=1,Kind="native-game-contact-projection-and-guest-response",Outcome=event.outcome,
            Semantics="native input gate plus actual validated guest response; not a guest-invoked API refusal",
            RunId=selection.RunId,Run=selection.Run,Session=selection.Session,HostProcess=host.identity,
            HostObservationRef=anchor.HostObservationRef,AnchorTick=anchor.AnchorTick,BodyId=body,
            BeginRef="authority:"..begin.sequence,NativeProjection=native,PhysicalBegin=record(host,obs,begin,"laneCommit"),
            Exchange=record(host,obs,exchange,"worker"),Completion=completion,
            Validation=record(host,obs,validated,"validatedWorkerReply"),WorkerReady=log.ready,WorkerShutdown=log.shutdown,WorkerFooter=log.footer}
        local leaf=denied and "contact-denied-read.json" or "contact-restored-read.json"
        local ref=publish(leaf,value)
        assert(type(ref)=="table" and type(ref.Path)=="string" and path.is_absolute(ref.Path) and src.pin(ref.Sha256) and
            path.filename(ref.Path)==leaf,"original contact composite publication missing")
        refs[i]=ref
    end
    for _,source in ipairs(sources) do assert(hash.sha256(source.Path):upper()==source.Sha256,"original contact-read source changed") end
    local denied_begin=obs.commits[anchor.AnchorTick+63];local restored_begin=obs.commits[anchor.AnchorTick+102]
    local evidence={SchemaVersion=1,Kind="original-native-contact-projection-evidence",
        Semantics="native game projection for guest plus actual guest response; no guest-invoked API claim",
        RunId=selection.RunId,Run=selection.Run,Session=selection.Session,HostProcess=host.identity,
        HostObservationRef=anchor.HostObservationRef,AnchorTick=anchor.AnchorTick,BodyId=body,
        DeniedBeginRef="authority:"..denied_begin.sequence,RestoredBeginRef="authority:"..restored_begin.sequence,
        DeniedReadRef=refs[1].Path.."@"..refs[1].Sha256,RestoredReadRef=refs[2].Path.."@"..refs[2].Sha256,
        Denied=refs[1],Restored=refs[2],Sources=data.array(sources)}
    assert(evidence.DeniedReadRef~=evidence.RestoredReadRef,"original contact read results alias")
    return publish("contact-read-evidence.json",evidence)
end