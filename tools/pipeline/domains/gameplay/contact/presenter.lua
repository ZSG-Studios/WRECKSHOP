-- Join the typed post-baseline and pre-offer receipts to independently retained lines.
-- Tagged unsigned integers preserve producer widths. A false placeholder denotes a
-- required, explicitly empty optional field (missing keys remain distinguishable).
local function refs(sample)
    return {DomainRef=sample.DomainRef,StreamRef=sample.StreamRef,SampleRef=sample.SampleRef,
            RecordRef=sample.RecordRef,Line=sample.Line}
end
local function width(value,kind)
    if type(value)~="string" then return nil end
    local digits=value:match("^"..kind..":(%d+)$")
    if not digits or (#digits>1 and digits:sub(1,1)=="0") then return nil end
    -- Fixture fields compare against exact Lua numbers. Live wide IDs use the session codec.
    local n=tonumber(digits)
    if n and n<=(kind=="u32" and 4294967295 or 9007199254740991) then return n end
end
local function clone(t)
    local copy={}
    for k,v in pairs(t) do copy[k]=v end
    return copy
end
local function size(t)
    local n=0
    for _ in pairs(t) do n=n+1 end
    return n
end

function fixture(m)
    local f=m.order.fixture(m)
    local q=f.Evidence.QpcOrder
    local children={}
    for i,role in ipairs({"Host","A:1","B:1"}) do
        local process=({9,11,12})[i]
        children[role]={Participant=role,Process=process,NativePid="u32:"..process,IncarnationRef="toy-incarnation-"..role,
            CaptureRef=i==1 and f.Anchor.HostObservationRef or f.OriginalLines[role:sub(1,1)].SourceRef}
    end
    local runs={Inputs=f,Lifetime={Children=children},WindowsInstance="u64:99"}
    for i,role in ipairs({"A","B"}) do
        local card,row=q[role],f.Clients[role].Rows[1]
        card.Process,card.Epoch,card.AdditionalBaselines,card.FirstOfferCount=nil,nil,nil,nil
        card.Baseline=refs(card.Baseline)
        if i==1 then card.FirstOffer=refs(card.FirstOffer) end
        row.positionMm,row.owner,row.revision,row.contacts={-100,0,0},false,0,0
        local receipt={
            binding={run="u64:81",session="u64:82",windows_instance="u64:99",host_process="u32:9",
                     role=role,attempt="u32:1",client_process="u32:"..(10+i),script_sha256=false},
            frequency=10000000,additional_baselines="u64:0",first_offer=false,
            baseline={epoch="u64:"..i,view_installed=true,counter={raw=100,lower=99,upper=101},
                state={tick=i==1 and "u64:695" or "u64:1024",body_id="u64:17",position_mm={-100,0,0},
                       owner=false,revision="u64:0",contacts="u32:0"}}}
        if i==1 then
            receipt.binding.script_sha256=m.v.scriptSha256
            receipt.first_offer={after_tick="u64:1024",confirmed_tick="u64:1024",writer_returned=true,
                intent={epoch="u64:1",sequence="u64:1",target_tick="u64:1030",action="Take"},
                counter={raw=103,lower=102,upper=104}}
        end
        runs[role]={result={Ok=false},receipt=receipt}
    end
    return runs
end

local function join(ref,kind,counter,process,epoch,frequency)
    local s=clone(ref)
    s.Kind,s.Process,s.Epoch,s.Frequency=kind,process,epoch,frequency
    s.Raw,s.Lower,s.Upper=counter.raw,counter.lower,counter.upper
    return s
end

-- Native client_d29_presenter_v1 is JSON. The fixture's width tags, false
-- placeholders and pre-encoded digest are never valid native inputs.
local null=import("core.base.json",{anonymous=true}).purenull
local function fields(data,t,n)
    assert(data.is_object(t) and size(t)==n,"unexpected ContactDenial presenter shape")
end

local function script_digest(data,bytes)
    assert(data.is_array(bytes) and #bytes==32,"missing original script digest bytes")
    local hex={}
    for i,b in ipairs(bytes) do
        assert(type(b)=="number" and b%1==0 and b>=0 and b<=255,"invalid script digest byte")
        hex[i]=string.format("%02X",b)
    end
    return table.concat(hex)
end

local function coordinate(data,ref,kind,counter,child,epoch,frequency)
    fields(data,ref,5)
    fields(data,counter,3)
    return join(ref,kind,counter,child.Process,epoch,frequency)
end

function native(data,scenario,joined,clients)
    local f,children=joined.Inputs,joined.Lifetime.Children
    local sel,q=scenario.Selection,f.Evidence.QpcOrder
    local pids,processes={},{}
    assert(size(children)==3,"expected the three original ContactDenial children")
    for _,who in ipairs({"Host","A:1","B:1"}) do
        local pid,process=children[who].NativePid,children[who].Process
        assert(process and not processes[process],"missing or duplicate logical capture process")
        processes[process]=true
        assert(type(pid)=="number" and pid>0 and pid%1==0 and pid<=4294967295 and not pids[pid],
            "missing or duplicate native participant PID")
        pids[pid]=true
    end
    for i,role in ipairs({"A","B"}) do
        local client,child=clients[role],children[role..":1"]
        local emitted=client.presenter
        fields(data,emitted,2)
        fields(data,emitted.result,1)
        assert(emitted.result.Ok==null,"missing original successful presenter return")
        local p=emitted.receipt
        fields(data,p,5)
        local id,base,raw=p.binding,p.baseline,client.baseline
        fields(data,id,8)
        fields(data,base,4)
        fields(data,base.state,6)
        assert(id.run==sel.Run and id.session==sel.Session and id.windows_instance==sel.WindowsInstance and
            id.host_process==children.Host.NativePid and id.client_process==child.NativePid and
            id.role==role and id.attempt==1 and p.additional_baselines==0 and base.epoch==raw.epoch and
            p.frequency==q.Domain.Frequency and type(p.frequency)=="number" and p.frequency%1==0 and
            p.frequency>0 and p.frequency<=9007199254740991,"foreign or incomplete presenter binding")
        local state=base.state
        assert(state.tick==raw.tick and state.body_id==raw.bodyId and state.owner==raw.owner and
            state.revision==raw.revision and state.contacts==raw.contacts and
            data.is_array(state.position_mm) and #state.position_mm==3,"original baseline state differs")
        for axis=1,3 do
            assert(state.position_mm[axis]==raw.positionMm[axis],"original baseline position differs")
        end
        local card=clone(q[role])
        assert(size(card)==(i==1 and 11 or 10) and card.ObservedInputCount==#client.inputs,
            "independent QPC card or client input count differs")
        q[role]=card
        card.Process,card.Epoch=child.Process,base.epoch
        card.AdditionalBaselines,card.FirstOfferCount=p.additional_baselines,p.first_offer==null and 0 or 1
        local applied=coordinate(data,card.Baseline,"PostBaseline",base.counter,child,base.epoch,p.frequency)
        applied.Tick,applied.BodyId,applied.ViewInstalled=raw.tick,f.Baselines[i].BodyId,base.view_installed
        card.Baseline=applied
        if role=="B" then
            assert(id.script_sha256==null and p.first_offer==null,"passive B supplied script or offer")
        else
            local o,input=p.first_offer,client.inputs[1]
            fields(data,o,5)
            fields(data,o.intent,4)
            assert(o.intent.epoch==input.epoch and o.intent.action=="Take" and input.action=="take" and
                o.intent.sequence==input.sequence and o.intent.target_tick==input.targetTick and
                o.confirmed_tick==input.confirmedTick and card.FirstOffer.Line==input.line,
                "native Take differs from original physical offer")
            local offer=coordinate(data,card.FirstOffer,"PreOffer",o.counter,child,o.intent.epoch,p.frequency)
            offer.AfterTick,offer.ConfirmedTick=o.after_tick,o.confirmed_tick
            offer.Sequence,offer.TargetTick=o.intent.sequence,o.intent.target_tick
            offer.Action,offer.WriterReturned,offer.ScriptSha256=input.action,o.writer_returned,script_digest(data,id.script_sha256)
            card.FirstOffer=offer
        end
    end
end

function review(m,runs)
    local issues={}
    for _,role in ipairs({"A","B"}) do
        local run=runs[role]
        if run.result and run.result.Err then
            issues[#issues+1]=role.." run failed: "..run.result.Err
        elseif not run.result or size(run.result)~=1 or run.result.Ok~=false then
            issues[#issues+1]=role.." run result unavailable"
        end
        if not run.receipt then issues[#issues+1]=role.." capture unavailable" end
    end
    if #issues>0 then return table.concat(issues," / ") end
    local children,f=runs.Lifetime.Children,clone(runs.Inputs)
    local pids,ids,instances={},{},{}
    if size(children)~=3 then return "Missing original presenter lifetime children." end
    for _,who in ipairs({"Host","A:1","B:1"}) do
        local c=children[who]
        local role=who:sub(1,1)
        local process=who=="Host" and f.Binding.HostProcess or f.Binding.Roles[role].Process
        local source=who=="Host" and f.Anchor.HostObservationRef or f.Evidence.OriginalLines[role].SourceRef
        local pid=c and width(c.NativePid,"u32")
        if not pid or pid==0 or pids[pid] or c.Participant~=who
            or ids[c.Process] or c.Process~=process or c.CaptureRef~=source or instances[c.IncarnationRef:lower()] then
            return "Original presenter child differs: "..who
        end
        pids[pid],ids[c.Process],instances[c.IncarnationRef:lower()]=true,true,true
    end
    f.Evidence=clone(f.Evidence)
    local q=clone(f.Evidence.QpcOrder)
    f.Evidence.QpcOrder=q
    for i,role in ipairs({"A","B"}) do
        local p,child=runs[role].receipt,children[role..":1"]
        local id=p.binding
        if size(p)~=5 or size(id)~=8 or id.script_sha256==nil then return "Incomplete or unexpected presenter fields." end
        if type(p.frequency)~="number" then return "Missing or mistyped presenter field: frequency" end
        if id.windows_instance~=runs.WindowsInstance or width(id.run,"u64")~=f.Binding.Run
            or width(id.session,"u64")~=f.Binding.Session or id.host_process~=children.Host.NativePid
            or id.role~=role or id.attempt~="u32:1" then return "Original presenter binding differs: "..role end
        if id.client_process~=child.NativePid then return "Unavailable original slot or stream binding: "..role end
        local base,row=p.baseline,f.Clients[role].Rows[1]
        if not base.counter then return "Missing or mistyped presenter field: counter" end
        local state=base.state
        if state.owner~=row.owner or width(state.tick,"u64")~=row.tick or tostring(width(state.body_id,"u64"))~=row.bodyId
            or width(state.revision,"u64")~=row.revision or width(state.contacts,"u32")~=row.contacts then
            return "Original physical baseline differs: "..role
        end
        for n=1,3 do
            if state.position_mm[n]~=row.positionMm[n] then return "Original physical position differs: "..role end
        end
        local card=clone(q[role])
        if size(card)~=(i==1 and 11 or 10) or size(card.Baseline)~=5 then return "Incomplete or unexpected presenter fields." end
        q[role]=card
        card.Process,card.Epoch=child.Process,width(base.epoch,"u64")
        card.AdditionalBaselines=width(p.additional_baselines,"u64")
        card.FirstOfferCount=p.first_offer and 1 or 0
        local sample=join(card.Baseline,"PostBaseline",base.counter,card.Process,card.Epoch,p.frequency)
        sample.ViewInstalled,sample.Tick,sample.BodyId=base.view_installed,width(state.tick,"u64"),row.bodyId
        card.Baseline=sample
        if role=="B" then
            if id.script_sha256~=false or p.first_offer~=false then return "Unexpected B script or offer." end
        else
            local o=p.first_offer
            if not o or size(o)~=5 or size(card.FirstOffer)~=5 then return "Incomplete or unexpected presenter fields." end
            local intent=o.intent
            if intent.action~="Take" or #id.script_sha256~=64 then return "Missing original Take or script digest." end
            local offer=join(card.FirstOffer,"PreOffer",o.counter,card.Process,width(intent.epoch,"u64"),p.frequency)
            offer.AfterTick,offer.ConfirmedTick=width(o.after_tick,"u64"),width(o.confirmed_tick,"u64")
            offer.Sequence,offer.TargetTick=width(intent.sequence,"u64"),width(intent.target_tick,"u64")
            offer.Action,offer.WriterReturned,offer.ScriptSha256="take",o.writer_returned,id.script_sha256
            card.FirstOffer=offer
        end
    end
    local reason,result=m.order.review(m,f)
    if not reason then
        assert(runs.Inputs.Evidence.QpcOrder.A.Process==nil, "normalized card polluted retained source")
        assert(result.evidence=="JoinedWindowsQpcOriginalStreams" and result.after==1024 and result.confirmed==1024,
               "unbound first offer")
    end
    return reason,result
end
