-- Replay the two recipients against the original ordered authority journal.
local function baseline(p,x,m,role)
    local h,who=p.common,x["Client"..role]
    local evidence=x.Launcher.Baselines[role]
    local b,shown,latest={},false,nil
    for line,text in ipairs(who.Lines) do
        if text:match("^client_observation ") then
            local v=h.view(text,h.identifier)
            assert(v and v.epoch==who.Epoch and v.baseline==(b.line==nil),"missing or repeated client baseline "..role)
            if v.baseline then
                b=v
                b.line=line
            end
            latest=v
        elseif text:match("^client_view ") then
            local epoch,tick,body=text:match("^client_view phase=movement local_us=%d+ epoch=(%d+) tick=(%d+) body_id=(%d+)$")
            assert(epoch and not shown and h.identifier(epoch)==who.Epoch and
                latest and latest.tick==tonumber(tick) and latest.bodyId==h.identifier(body),"invalid movement view "..role)
            shown=true
        end
    end
    assert(b.line and shown,"missing movement view or baseline "..role)
    local log=x.OriginalLogs[role]
    assert(h.matches(evidence.Record,{role=role,attempt=1,identity=who.Process,log=log,baselineEpoch=who.Epoch})
        and h.matches(evidence.Header,{kind="capture",schemaVersion=1,role="client",runId=who.Run,
            sessionId=who.Session,process=who.Process})
        and h.matches(evidence.Phase,{signal="supplemental-"..role:lower().."-baseline",role=role,attempt=1,
            process=who.Process,log=log,line=b.line,epoch=who.Epoch,tick=b.tick}),"wrong launcher baseline "..role)
    local admission,pub
    for _,r in ipairs(x.AuthorityCapture) do
        if r.kind=="admittedPeer" and r.epoch==who.Epoch then
            assert(not admission and r.player==who.Player and r.peer==who.Peer and h.integer(r.tick)
                and r.tick<m.Anchor-4,"wrong or repeated admission "..role)
            admission=r
        elseif r.kind=="publishState" and r.peer==who.Peer and r.epoch==who.Epoch and r.tick==b.tick then
            assert(not pub,"repeated baseline publication "..role)
            pub=r
        end
    end
    local a=role=="A"
    assert(admission and pub and admission.sequence<pub.sequence and b.tick>=admission.tick and
        b.tick<=m.LauncherAnchor+(a and 20 or 784) and b.bodyId==m.Body and h.equal(b.positionMm,{-100,0,0}) and
        b.contacts==0 and b.owner==(a and "None" or x.ClientA.Player),"wrong selected baseline "..role)
    assert(h.matches(pub.state,{bodyId=m.Body,owner=a and p.json.purenull or x.ClientA.Player,
        revision=b.revision,contacts=b.contacts}) and h.integer(b.revision,0) and
        h.equal(pub.state.positionMm,b.positionMm),"wrong baseline publication state "..role)
end

local function bundle(p,leg,source,part)
    local h,ioe=p.common,p.evidence
    ioe.pin(p,source.Launch,leg.." reviewed Launch")
    local launch=ioe.document(p,source.Launch)
    assert(ioe.encode(p,launch)==ioe.encode(p,part.draft),"independently reviewed Launch differs from originals "..leg)
    local x={Leg=leg,EligibilityByTarget={},AuthorityCapture=part.rows,OriginalLogs={}}
    for _,key in ipairs({"Profile","Feature","ProtocolSchema","SegmentAnchorTick","Launcher","Origins","Identity"}) do
        x[key]=launch[key]
    end
    assert(p.data.is_array(launch.Offers) and #launch.Offers==5,"expected five reviewed offers")
    for i,r in ipairs(launch.Offers) do
        local tick=part.manifest.Anchor+i-1
        assert(h.matches(r,{Action="right",QASourceTick=tick,LastOfferConfirmedTick=tick,EligibleTick=tick-4,
            TargetTick=tick+12}),"changed offer timeline")
        x.EligibilityByTarget[h.decimal(r.TargetTick)]=r.EligibleTick
    end
    for _,role in ipairs({"A","B","Worker"}) do
        local key=role=="Worker" and role or "Client"..role
        local record=launch[key]
        assert(h.matches(record,{Complete=true,Dropped=0,Exit=0}),"unclosed original "..role)
        for name in pairs(record) do
            assert(name:lower()~=(role=="Worker" and "rows" or "lines"),"prefilled original log "..role)
        end
        if role=="Worker" then
            x.WorkerStreams=p.data.array({h.clone(record,{rows=part.worker})})
        else
            x.OriginalLogs[role]=path.filename(source[role].Path)
            x[key]=h.clone(record,{Lines=ioe.lines(p,source[role],role)})
        end
    end
    return x
end

local function compare(p,docs)
    local h,m,refs=p.common,docs.Manifest,docs.References
    assert(h.count(m)==2 and h.count(refs)==2 and m.zero.Run~=m.impaired.Run and
        m.zero.Session~=m.impaired.Session and m.zero.AuthorityCapture~=m.impaired.AuthorityCapture,
        "require two distinct reviewed gameplay legs")
    for _,leg in ipairs({"zero","impaired"}) do
        local x,plan,r=docs[leg],m[leg],refs[leg]
        assert(type(plan.AuthorityCapture)=="string" and #plan.AuthorityCapture<=128 and
            plan.AuthorityCapture:match("^[%w][%w_.%-]*$"),"invalid authority capture name")
        for _,role in ipairs({"A","B"}) do
            local who=x["Client"..role]
            for _,key in ipairs({"Player","Peer","Epoch","Process"}) do
                assert(h.capture_id(who[key]),"invalid recipient "..role.." "..key)
            end
        end
        assert(p.data.is_object(r.Collected.CallbackLinks),"missing independent callback links")
        for group in pairs(plan.Sources) do
            assert(r[group] and p.data.is_array(r[group].Sequences),"missing independent "..group.." sequence array")
        end
        local streams,reason=p.pair.leg(p,x,plan,r,leg)
        assert(streams,reason or "missing public projection")
        for _,role in ipairs({"A","B"}) do baseline(p,x,plan,role) end
        local status,witness=p.finish.witness(h,x.AuthorityCapture,leg,plan.Anchor)
        assert(status=="bound" and p.finish.retained(h,x.Launcher.observedFinish,witness)=="pass",
            "closed Host witness differs")
        local verdict=p.ledger.reconcile(h,x,streams,witness)
        assert(verdict=="proved",verdict)
        verdict=p.pair.motion(h,x,streams,r)
        assert(verdict=="pass",verdict)
        p.pair.compare_ticks(p,x,streams)
    end
end

function project(p,request,phase)
    local sources=request.Sources
    assert(p.data.is_object(sources) and p.common.count(sources)==2 and
        sources.zero.Reviewed.Run~=sources.impaired.Reviewed.Run and
        sources.zero.Reviewed.RunId~=sources.impaired.Reviewed.RunId,"require distinct zero and impaired runs")
    local docs={Manifest={},References={}}
    for _,leg in ipairs({"zero","impaired"}) do
        local part=p.binding.inspect(p,leg,sources[leg])
        if phase=="draft" then docs[leg]=part.draft
        else
            docs.Manifest[leg],docs.References[leg]=part.manifest,part.refs
            docs[leg]=bundle(p,leg,sources[leg],part)
        end
    end
    if phase=="draft" then return {zero=docs.zero,impaired=docs.impaired} end
    compare(p,docs)
    return docs
end

function reviewed(p,paths,originals)
    local docs={}
    for _,name in ipairs({"Manifest","References","zero","impaired"}) do
        docs[name]=p.evidence.document(p,paths[name])
        local replay=p.evidence.document(p,originals[name])
        assert(p.evidence.encode(p,docs[name])==p.evidence.encode(p,replay),
            "paired "..name.." differs from original-source replay")
    end
    compare(p,docs)
end
