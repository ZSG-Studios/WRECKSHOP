-- Join the typed post-baseline and pre-offer receipts to independently retained lines.
-- Tagged unsigned integers preserve producer widths. A false placeholder denotes a
-- required, explicitly empty optional field (missing keys remain distinguishable).
local function refs(sample)
    return {DomainRef=sample.DomainRef,StreamRef=sample.StreamRef,SampleRef=sample.SampleRef,
            RecordRef=sample.RecordRef,Line=sample.Line}
end
local function width(value,kind)
    if type(value)~="string" then return nil end
    return tonumber(value:match("^"..kind..":(%d+)$"))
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
        if not c or c.Participant~=who or (width(c.NativePid,"u32") or 0)<=0 or pids[c.NativePid]
            or ids[c.Process] or c.Process~=process or c.CaptureRef~=source or instances[c.IncarnationRef:lower()] then
            return "Original presenter child differs: "..who
        end
        pids[c.NativePid],ids[c.Process],instances[c.IncarnationRef:lower()]=true,true,true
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
