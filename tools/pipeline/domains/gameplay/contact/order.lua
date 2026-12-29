-- A sampled post-baseline interval must finish strictly before A's first offer.
-- No wall clock is substituted for Windows QPC, even on a non-Windows host.
local function text(x) return type(x)=="string" and x:find("%S") end
local function same(a,b) return a:lower()==b:lower() end
local function positive_integer(n)
    return type(n)=="number" and n>0 and n<=9007199254740991 and n%1==0
end

function fixture(m)
    local f=m.physics.fixture(m,"numeric",{swap=true})
    local e=f.Evidence
    e.CausalOrder=nil
    e.BaselineOrderRef="synthetic-boot-run-domain"
    e.SlotReviewRef="synthetic-independent-slot-review"
    local q={Domain={Platform="Windows",Clock="QPC",DomainRef=e.BaselineOrderRef,VerifiedSameBoot=true,
        RunId=f.Anchor.RunId,Run=81,Session=82,HostProcess=9,Frequency=10000000}}
    for i,role in ipairs({"A","B"}) do
        local base,lines=f.Baselines[i],e.OriginalLines[role]
        q[role]={SlotReviewRef=e.SlotReviewRef,SlotWitnessRef="synthetic-slot-"..role,Slot=i,
            Player=f.Binding.Roles[role].Player,Participant=base.Participant,Process=base.Process,Epoch=base.Epoch,
            StreamRef=lines.SourceRef,Complete=true,Lost=0,ObservedInputCount=i==1 and 12 or 0,
            AdditionalBaselines=0,FirstOfferCount=2-i,
            Baseline={Kind="PostBaseline",DomainRef=e.BaselineOrderRef,StreamRef=lines.SourceRef,
                Process=base.Process,Epoch=base.Epoch,SampleRef="synthetic-qpc-"..role,RecordRef=base.SourceRef,
                Frequency=10000000,Raw=100,Lower=99,Upper=101,ViewInstalled=true,Line=base.Line,
                Tick=base.Tick,BodyId=base.BodyId}}
    end
    local rows=f.Clients.A.Rows
    rows[2].line,rows[3].line,rows[4].line=510,511,525
    e.OriginalLines.A.CueLine=511
    q.A.FirstOffer={Kind="PreOffer",DomainRef=e.BaselineOrderRef,StreamRef=q.A.StreamRef,Process=11,Epoch=1,
        SampleRef="synthetic-preoffer",RecordRef="synthetic-A-offer",Frequency=10000000,Raw=103,Lower=102,
        Upper=104,Line=400,Sequence=1,WriterReturned=true,AfterTick=1024,ConfirmedTick=1024,TargetTick=1030,
        Action="take",ScriptSha256=m.v.scriptSha256}
    e.OriginalLines.A.FirstOffer={RecordRef="synthetic-A-offer",StreamRef=q.A.StreamRef,Process=11,Epoch=1,
        Line=400,Sequence=1,ConfirmedTick=1024,TargetTick=1030,Action="take"}
    e.QpcOrder=q
    return f
end

local function sample(s, domain, owner, kind)
    if not s or s.Kind~=kind or s.DomainRef~=domain.DomainRef or s.StreamRef~=owner.StreamRef
        or s.Process~=owner.Process or s.Epoch~=owner.Epoch or s.Frequency~=domain.Frequency
        or not text(s.SampleRef) or not positive_integer(s.Line) then
        return "Unavailable bound presenter sample: "..kind
    end
    -- Both adjacent bounds must remain exact in the Lua number domain.
    if not positive_integer(s.Raw) or s.Raw>9007199254740990 then
        return "Unavailable valid signed QPC interval."
    end
    if s.Lower~=s.Raw-1 or s.Upper~=s.Raw+1 then return "Unavailable exact retained QPC bounds." end
end

-- The producer's after_tick and the independently observed confirmed_tick
-- are separate facts. Both must match the authored first eligibility.
local function ordered(f,script,digest,first,target)
    local e,b=f.Evidence,f.Binding
    local q=e.QpcOrder
    if not q or e.CausalOrder or e.LaunchOrder then return "Expected one independent Windows QPC order witness." end
    if #f.Scripts~=1 or f.Scripts[1].Bytes~=script or f.Scripts[1].Sha256~=digest then
        return "Expected exactly one matching A:1 script and passive B:1."
    end
    local d=q.Domain
    if d.Platform~="Windows" or d.Clock~="QPC" or d.DomainRef~=e.BaselineOrderRef or d.VerifiedSameBoot~=true
        or d.RunId~=f.Anchor.RunId or d.Run~=b.Run or d.Session~=b.Session or d.HostProcess~=b.HostProcess
        or not positive_integer(d.Frequency) then return "Unavailable independently verified Windows QPC domain." end
    if not text(e.SlotReviewRef) then return "Unavailable independent original slot verification." end
    if not text(q.A.StreamRef) or not text(q.B.StreamRef) or same(q.A.StreamRef,q.B.StreamRef) then
        return "Expected distinct retained original A and B streams."
    end
    for i,role in ipairs({"A","B"}) do
        local card,base,who,line=q[role],f.Baselines[i],b.Roles[role],e.OriginalLines[role]
        if card.SlotReviewRef~=e.SlotReviewRef or not text(card.SlotWitnessRef) or card.Slot~=i
            or card.Player~=who.Player or card.Participant~=base.Participant or card.Process~=base.Process
            or card.Process~=who.Process or card.Epoch~=base.Epoch or card.Epoch~=who.Epoch
            or card.StreamRef~=line.SourceRef or line.BaselineRef~=base.SourceRef then
            return "Unavailable original slot or stream binding: "..role
        end
        if card.Complete~=true or card.Lost~=0 or card.AdditionalBaselines~=0 or card.FirstOfferCount~=2-i then
            return "Unavailable complete original presenter evidence: "..role
        end
        local s=card.Baseline
        local reason=sample(s,d,card,"PostBaseline")
        if reason then return reason end
        if s.ViewInstalled~=true then return "Unavailable original installed baseline view: "..role end
        if s.Tick~=base.Tick or s.BodyId~=base.BodyId or s.RecordRef~=base.SourceRef or s.Line~=line.BaselineLine or s.Line~=base.Line then
            return "Unavailable original baseline coordinates: "..role
        end
    end
    if same(q.A.SlotWitnessRef,q.B.SlotWitnessRef) or q.A.Player==q.B.Player or q.A.Epoch==q.B.Epoch then
        return "Unavailable distinct original slot witnesses."
    end
    local _,count=script:gsub("\n","")
    if q.A.ObservedInputCount~=count then return "Original A input inventory differs from the contact script." end
    local offer=q.A.FirstOffer
    local err=sample(offer,d,q.A,"PreOffer")
    if err then return err end
    if q.B.ObservedInputCount~=0 or q.B.FirstOffer or offer.WriterReturned~=true or offer.Line<=q.A.Baseline.Line
        or not text(offer.RecordRef) or offer.RecordRef==f.Baselines[1].SourceRef or offer.RecordRef==f.Baselines[2].SourceRef
        or offer.Sequence~=1 or offer.AfterTick~=first or offer.ConfirmedTick~=first or offer.TargetTick~=target
        or offer.Action~="take" or offer.ScriptSha256~=digest then
        return "Unavailable original A first offer and passive B."
    end
    local retained=e.OriginalLines.A
    for _,key in ipairs({"RecordRef","StreamRef","Process","Epoch","Line","Sequence","ConfirmedTick","TargetTick","Action"}) do
        if not retained.FirstOffer or retained.FirstOffer[key]~=offer[key] or offer.Line>=retained.CueLine then
            return "Unavailable matching original physical A offer."
        end
    end
    local a,b=q.A.Baseline,q.B.Baseline
    if same(a.SampleRef,b.SampleRef) or same(a.SampleRef,offer.SampleRef) or same(b.SampleRef,offer.SampleRef) then
        return "Unavailable distinct retained QPC samples."
    end
    if a.Upper>=offer.Lower or b.Upper>=offer.Lower then return "Unavailable strict baseline-before-offer QPC separation." end
    return nil,{bootstrap=b.Upper,offer=offer.Lower,after=offer.AfterTick,confirmed=offer.ConfirmedTick,
        evidence="JoinedWindowsQpcOriginalStreams"}
end

function native(f,plan)
    local first=plan.FirstOfferTick
    local why,order=ordered(f,plan.ClientA.Bytes,plan.ClientA.Sha256,first,first+plan.InputLeadTicks)
    assert(not why,why)
    -- Both baseline intervals precede the offer. Retain their outer bounds
    -- for the launcher's independent reservation check.
    local q=f.Evidence.QpcOrder
    order.baselineLower=math.min(q.A.Baseline.Lower,q.B.Baseline.Lower)
    order.offerUpper=q.A.FirstOffer.Upper
    return order
end

function review(m,f)
    local why,order=ordered(f,m.v.script,m.v.scriptSha256,1024,1030)
    if why then return why end
    local reason,result=m.physics.review(m,f,"joined",{})
    if reason then return reason end
    for key,value in pairs(order) do result[key]=value end
    return nil,result
end
