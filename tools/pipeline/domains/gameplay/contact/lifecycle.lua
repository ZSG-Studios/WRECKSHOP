-- Keep fixture generation separate from the public slot and lifetime joins.
local ids=import("identity",{rootdir=path.join(os.scriptdir(),"../session"),anonymous=true})
local participants={"Host","A:1","B:1"}
local roles={"A","B"}
local function clone(t)
    local out={}
    for k,v in pairs(t) do out[k]=v end
    return out
end
local function text(s) return type(s)=="string" and s:find("%S")~=nil end
local function synthetic_scenario(m, expected)
    local runs=m.presenter.fixture(m)
    local f,l=runs.Inputs,runs.Lifetime
    local e=f.Evidence
    local q=e.QpcOrder
    local ids=expected.captures or {9,11,12}
    local selection={Mode="ContactDenial",Addon="movement-rust",RunId="synthetic-81",Run=81,Session=82,HostProcess=ids[1],
        PlayerA=71,PlayerB=72,WindowsInstance="u64:99",StartupRef="toy-review",OwnerReleaseRef="toy-owner",
        SlotReviewRef="synthetic-independent-slot-review",QpcDomainRef="synthetic-boot-run-domain",VectorSha256=m.v.originalSha256}
    local capture="toy-original-closed-capture"
    l.RunId,l.Run,l.Session,l.CaptureRef="synthetic-81",81,82,capture
    l.ReviewRef,l.LauncherRef,l.ScopeRef="toy-lifetime-review","toy-native-launcher","toy-local-scope"
    l.StartRef,l.ContinuityRef,l.TerminalRef,l.DrainRef="launcher-start","launcher-continuity","launcher-terminal","launcher-drain"
    local scope={RunId="synthetic-81",Run=81,Session=82,CaptureRef=capture,ObservationRef="toy-distinct-scope-observation",
        LifetimeReviewRef=l.ReviewRef,LauncherRef=l.LauncherRef,ScopeRef=l.ScopeRef,Platform="Windows",Clock="QPC",
        DomainRef="synthetic-boot-run-domain",WindowsInstance="u64:99",Captures={}}
    for i,participant in ipairs(participants) do
        local child=l.Children[participant]
        child.Process,child.LauncherRef=ids[i],l.LauncherRef
        child.StartRef,child.TerminalRef,child.DrainRef="start-"..participant,"terminal-"..participant,"drain-"..participant
        scope.Captures[participant]=child.CaptureRef
    end
    -- Capture identities can be wider than a native PID. Keep the latter untouched.
    f.Binding.HostProcess,f.Journal.Header.process,e.HostProcess,q.Domain.HostProcess=ids[1],ids[1],ids[1],ids[1]
    e.OriginalLines.A.FirstOffer.Process=ids[2]
    for i,r in ipairs(roles) do
        local id=ids[i+1]
        f.Binding.Roles[r].Process,f.Clients[r].Header.process,e.OriginalLines[r].Process,f.Baselines[i].Process=id,id,id,id
    end
    q.Domain.VerifiedSameBoot=nil
    local original={RunId="synthetic-81",Participant="A:1",Slot=1,Player=71,Process=ids[2],SlotReviewRef=selection.SlotReviewRef,
                    SlotWitnessRef=q.A.SlotWitnessRef,ScriptSha256=m.v.scriptSha256}
    runs.CaptureRef,runs.SharedScope=capture,scope
    return {Selection=selection,Anchor=clone(f.Anchor),OriginalA=original,Closure=runs}
end

local max="u64:18446744073709551615"
local first="u64:9007199254740993"
local function snapshot(s)
    local a=clone(s.OriginalA)
    a.Fact=clone(s.prefix[1])
    local c=s.prefixClient
    local peer=clone(c.PeerRows[1])
    peer.ConnectedRef,peer.CaptureRef=c.ConnectedRef,c.CaptureRef
    return {OriginalA=a,OriginalPeer=peer}
end

function fixture(m,mode,expected,phase,reopen)
    local s=synthetic_scenario(m,expected)
    if mode=="scenario" then return s end
    s.Header={kind="authorityCapture",schemaVersion=1,runId=81,sessionId=82,process=9}
    s.Rows,s.Clients,s.Registration={},{},{}
    for i,role in ipairs(roles) do
        local timestamp="u64:9007199254741250"
        local occurrence=i==1 and 41 or 18
        local localId=i==1 and first or max
        local seq=i==1 and first or "u64:9007199254740994"
        local stream="synthetic-"..role.."-lines"
        local connected="toy-original-connected-"..role
        s.Registration[role]={RunId=s.Selection.RunId,Participant=role..":1",SlotReviewRef=s.Selection.SlotReviewRef,
            SlotWitnessRef="synthetic-slot-"..role,Process=10+i,Peer=20+i,Epoch=i,Player=70+i,SlotSequence=seq,SlotTick=695,
            ClientCaptureRef=stream,ConnectedRef=connected,ConnectedSequence=occurrence,ConnectedElapsedNs=timestamp,
            ConnectedLocalEntity=max,ConnectedLocalId=localId}
        s.Rows[i]={kind="gamePlayerSlot",sequence=seq,peer=20+i,epoch=i,player=70+i,slot=i,tick=695,remoteId=localId}
        s.Clients[role]={Header={kind="capture",schemaVersion=1,role="client",runId=81,sessionId=82,process=10+i},
            CaptureRef=stream,ConnectedRef=connected,PeerRows={{kind="gamePeerConnected",sequence=occurrence,
            elapsedNs=timestamp,localEntity=max,localId=localId}}}
    end
    s.Registration.A.ScriptSha256=s.OriginalA.ScriptSha256
    s.prefix,s.prefixClient={s.Rows[1]},s.Clients.A
    if mode=="caller" then s.Anchor.Run,s.Anchor.Session,s.Anchor.HostProcess=81,82,9 end
    if expected.peer then
        s.Rows[1].peer,s.Registration.A.Peer=max,max
        s.Rows[1].tick,s.Registration.A.SlotTick="u64:9007199254741003","u64:9007199254741003"
    end
    s.early=snapshot(s)
    if phase=="closed" and not reopen then
        -- A late mutation must reach the closed comparator, without rewriting
        -- what was available when the caller requested passive B.
        local client=clone(s.prefixClient)
        client.Header=clone(client.Header)
        client.PeerRows={clone(client.PeerRows[1])}
        s.retainedPrefix={Selection=clone(s.Selection),Anchor=clone(s.Anchor),Header=clone(s.Header),
            Registration={A=clone(s.Registration.A)},OriginalA=clone(s.OriginalA),
            prefix={clone(s.prefix[1])},prefixClient=client}
    end
    return s
end

local function selection(s,m,mode)
    local sel=clone(s.Selection)
    -- This fixture encodes typed tokens as strings. Only the known synthetic
    -- token is converted here. The public reader rejects string identities.
    if sel.WindowsInstance=="u64:99" then sel.WindowsInstance=99 end
    local prepare=mode=="caller" and m.plan.caller or m.plan.scenario
    local scenario,reason=prepare(sel,s.Anchor)
    if scenario then
        assert(scenario.Selection~=sel and scenario.Anchor~=s.Anchor and scenario.Anchor.AnchorTick==s.Anchor.AnchorTick,
            "missing independent selection and anchor copies")
    end
    return scenario,reason
end

local function request_b(s,m,scenario)
    local plan=scenario.Plan
    local passive,why=m.plan.passive(scenario,s.OriginalA)
    if not passive then return why end
    assert(plan.ClientA.Bytes==m.v.script and plan.ClientA.Sha256==m.v.scriptSha256 and
        scenario.ClientA.Slot==1 and passive.Player==s.Selection.PlayerB and passive.Script==plan.ClientB.Bytes,
        "wrong independent contact assignment")
    return nil,{passive=passive.Participant,slot=passive.Slot,script=plan.ClientA.Bytes,
        first=plan.FirstOfferTick,start=plan.FirstAuthorityTick,last=plan.FinalAuthorityTick}
end

local function lifetime(s)
    local sel,c=s.Selection,s.Closure
    local l,scope,f=c.Lifetime,c.SharedScope,c.Inputs
    if not text(c.CaptureRef) or f.Anchor.AnchorTick~=s.Anchor.AnchorTick or f.Anchor.RunId~=s.Anchor.RunId
        or f.Anchor.HostObservationRef~=s.Anchor.HostObservationRef then return "same original closed pair" end
    if not l then return "closed launcher lifetime" end
    if not scope then return "separate observed Windows scope" end
    for _,key in ipairs({"StartRef","ContinuityRef","TerminalRef","DrainRef","ReviewRef","LauncherRef","ScopeRef"}) do
        if not text(l[key]) then return "launcher lifetime "..key end
    end
    for _,record in ipairs({l,scope}) do
        if record.RunId~=sel.RunId or record.Run~=sel.Run or record.Session~=sel.Session or record.CaptureRef~=c.CaptureRef then
            return "original run/session closure"
        end
    end
    if scope.WindowsInstance~=sel.WindowsInstance or scope.WindowsInstance=="u64:0" then return "original instance token" end
    local e=f.Evidence
    local domain=e.QpcOrder.Domain
    if scope.Platform~="Windows" or scope.Clock~="QPC" or scope.DomainRef~=sel.QpcDomainRef or scope.LauncherRef~=l.LauncherRef
        or scope.ScopeRef~=l.ScopeRef or scope.LifetimeReviewRef~=l.ReviewRef or not text(scope.ObservationRef)
        or scope.ObservationRef==l.ReviewRef or domain.DomainRef~=scope.DomainRef or domain.Clock~=scope.Clock
        or domain.Platform~=scope.Platform or domain.HostProcess~=sel.HostProcess or domain.RunId~=sel.RunId
        or domain.Run~=sel.Run or domain.Session~=sel.Session or e.BaselineOrderRef~=scope.DomainRef then
        return "distinct observed Windows QPC scope"
    end
    if domain.VerifiedSameBoot~=nil and domain.VerifiedSameBoot~=true then return "contradictory same-boot evidence" end
    local seen={}
    for i,who in ipairs(participants) do
        local child=l.Children[who]
        if not child then return "original Host, A:1 and B:1" end
        local role=roles[i-1]
        local process=i==1 and sel.HostProcess or f.Binding.Roles[role].Process
        local capture=i==1 and s.Anchor.HostObservationRef or e.OriginalLines[role].SourceRef
        if child.Participant~=who or child.Process~=process or child.LauncherRef~=l.LauncherRef or
            child.CaptureRef~=capture or scope.Captures[who]~=capture or not text(capture) then
            return "original "..who.." capture association"
        end
        for _,key in ipairs({"StartRef","TerminalRef","DrainRef","IncarnationRef"}) do
            if not text(child[key]) then return "original "..who.." "..key end
        end
        for _,ref in ipairs({child.IncarnationRef,capture}) do
            if seen[ref:lower()] then return "incarnations and captures must be distinct" end
            seen[ref:lower()]=true
        end
    end
    -- Complete the join on a copy. No same-boot bit can stand in for independent custody.
    local joined=clone(c)
    joined.Inputs=clone(f)
    joined.Inputs.Evidence=clone(e)
    local q=clone(e.QpcOrder)
    q.Domain=clone(domain)
    q.Domain.VerifiedSameBoot=true
    joined.Inputs.Evidence.QpcOrder=q
    return nil,joined
end

-- Compare decimal occurrences as strings, retaining adjacent IDs above 2^53.
local function decimal(value,allow_zero)
    if type(value)=="table" then
        local raw=value[false]
        if type(raw)=="string" and raw:match("^[1-9]%d*$") and
            (#raw<20 or (#raw==20 and raw<="18446744073709551615")) then return raw end
    end
    if allow_zero and (value==0 or value=="u64:0") then return "0" end
    if type(value)=="number" and value>0 and value%1==0 and value<9007199254740992 then
        return string.format("%.0f",value)
    end
    if type(value)=="string" then
        local digits=value:match("^u64:([1-9]%d*)$")
        if digits and (#digits<20 or (#digits==20 and digits<="18446744073709551615")) then return digits end
    end
end

local function before(a,b)
    return #a<#b or (#a==#b and a<b)
end

local function slot(s,i,v,r)
    local role=roles[i]
    local a,head,sel=type(s.Registration)=="table" and s.Registration[role],s.Header,s.Selection
    if type(head)~="table" or head.kind~="authorityCapture" or head.schemaVersion~=1 or
        head.runId~=sel.Run or head.sessionId~=sel.Session or head.process~=sel.HostProcess then
        return "Host header identity"
    end
    if type(r)~="table" or not decimal(r.tick) then return "gamePlayerSlot tick" end
    if type(a)~="table" or a.RunId~=sel.RunId or a.Participant~=role..":1" or a.SlotReviewRef~=sel.SlotReviewRef
        or (type(a.Process)~="number" and not ids.wide(a.Process)) or not decimal(a.Process) or a.Process==sel.HostProcess
        or r.kind~="gamePlayerSlot" or r.slot~=i or not decimal(r.epoch) or not decimal(r.peer)
        or decimal(a.Epoch)~=decimal(r.epoch) or decimal(a.Peer)~=decimal(r.peer)
        or a.Player~=sel["Player"..role] or r.player~=a.Player or before(decimal(r.tick),decimal(s.Anchor.ObservedTick)) then
        return "match original "..role..":1"
    end
    if not text(a.SlotWitnessRef) then return "SlotWitnessRef" end
    if not decimal(a.SlotTick) or decimal(a.SlotTick)~=decimal(r.tick) or not decimal(a.SlotSequence)
        or decimal(a.SlotSequence)~=decimal(r.sequence) then return "slot witness occurrence differs for "..role..":1" end
    if i==1 and a.ScriptSha256~=v.scriptSha256 then return "exact script binding" end
end

local function peer(s,i,client,fact)
    local role=roles[i]
    local a=s.Registration[role]
    local h=type(client)=="table" and client.Header
    if type(h)~="table" or h.kind~="capture" or h.role~="client" or h.schemaVersion~=1 then return "capture header differs" end
    if h.runId~=s.Header.runId or h.sessionId~=s.Header.sessionId or h.process~=a.Process or
        not text(client.CaptureRef) or client.CaptureRef~=a.ClientCaptureRef then return "capture association differs" end
    if not text(a.ConnectedRef) or a.ConnectedRef~=client.ConnectedRef then return "Connected reference differs" end
    if client.CaptureRef:lower()==client.ConnectedRef:lower() then return "capture aliases Connected occurrence" end
    if type(client.PeerRows)~="table" or #client.PeerRows~=1 or type(client.PeerRows[1])~="table" or
        client.PeerRows[1].kind~="gamePeerConnected" then return "one unambiguous original "..role..":1" end
    local row=client.PeerRows[1]
    for _,key in ipairs({"sequence","elapsedNs","localEntity","localId"}) do
        local actual,retained=row[key],a["Connected"..key:sub(1,1):upper()..key:sub(2)]
        local observed,witness=decimal(actual,true),decimal(retained,true)
        if not observed or not witness then return "Invalid original Connected "..key end
        if (key=="sequence" and observed=="0") or observed~=witness then return "occurrence differs: "..key end
    end
    if decimal(row.localId,true)~=decimal(fact.remoteId,true) then return "Host slot remoteId" end
end

local function prefix(m,s,mode)
    if type(s.prefix)~="table" then return "prefix unavailable" end
    if #s.prefix~=1 then return "exactly one" end
    local fact=s.prefix[1]
    local why=slot(s,1,m.v,fact)
    if why then return why end
    local a=s.Registration.A
    if type(s.OriginalA)~="table" or a.Process~=s.OriginalA.Process or a.SlotWitnessRef~=s.OriginalA.SlotWitnessRef then
        return "early original assignment"
    end
    if mode~="slot" then return peer(s,1,s.prefixClient,fact) end
end

local function projections(m,s,mode,phase,reopen)
    if phase=="early" then return nil,{peer=s.prefix[1].peer,tick=s.prefix[1].tick} end
    if type(s.Rows)~="table" or #s.Rows~=2 then return "exactly two original closed slots" end
    if reopen then s.early=snapshot(s) end
    for i,role in ipairs(roles) do
        local why=slot(s,i,m.v,s.Rows[i])
        if why then return why end
        if mode~="slot" then
            why=peer(s,i,s.Clients[role],s.Rows[i])
            if why then return why end
        end
    end
    local slotA,slotB=s.Rows[1],s.Rows[2]
    local a,b=s.Registration.A,s.Registration.B
    if a.Process==b.Process or decimal(a.Peer)==decimal(b.Peer) or a.Player==b.Player or decimal(a.Epoch)==decimal(b.Epoch)
        or a.SlotWitnessRef:lower()==b.SlotWitnessRef:lower() then return "aliases an original" end
    if not before(decimal(slotA.sequence),decimal(slotB.sequence)) or before(decimal(slotB.tick),decimal(slotA.tick)) then
        return "closed slot order"
    end
    if mode~="slot" then
        if decimal(slotA.remoteId,true)==decimal(slotB.remoteId,true) or a.ConnectedRef:lower()==b.ConnectedRef:lower()
            or a.ClientCaptureRef:lower()==b.ClientCaptureRef:lower() then return "aliases an original" end
        local original=s.early.OriginalPeer
        if original.CaptureRef~=a.ClientCaptureRef or original.ConnectedRef~=a.ConnectedRef then return "Closed Connected pair" end
        for _,key in ipairs({"sequence","elapsedNs","localId","localEntity"}) do
            if original[key]~=s.Clients.A.PeerRows[1][key] then return "Closed original A Connected occurrence changed: "..key end
        end
        for _,role in ipairs(roles) do
            if s.Clients[role].CaptureRef~=s.Closure.Inputs.Evidence.OriginalLines[role].SourceRef then
                return "original presenter capture references"
            end
        end
    end
    for key,value in pairs(s.OriginalA) do
        if s.early.OriginalA[key]~=value then return "early original assignment" end
    end
    for key,value in pairs(slotA) do
        if s.early.OriginalA.Fact[key]~=value then return "original A slot fact changed" end
    end
    for i,role in ipairs(roles) do
        local who=s.Closure.Inputs.Binding.Roles[role]
        local fact,r=s.Rows[i],s.Registration[role]
        local tick=decimal(fact.tick)
        local bound=decimal(who.BaselineTick)
        if not bound or before(bound,tick) then return role.." baseline precedes its slot" end
        if who.Process~=r.Process or who.Epoch~=fact.epoch or who.Peer~=fact.peer
            or s.Closure.Inputs.Evidence.QpcOrder[role].SlotWitnessRef~=r.SlotWitnessRef then return "presenter association differs" end
    end
    if mode=="caller" then
        if not s.Closure.A or not s.Closure.B then return "Both original completed" end
        if s.embeddedB then return "separate original completed" end
    end
end

-- Live callers supply the actual retained prefix and closed records. No
-- fixture, late reconstruction of the prefix or mutating control is run.
function original(s,v)
    local why=prefix({v=v},s,"caller")
    assert(not why,why)
    return snapshot(s)
end

function closed(s,v)
    local why=projections({v=v},s,"caller","closed",false)
    assert(not why,why)
    local reason,joined=lifetime(s)
    assert(not reason,reason)
    return joined
end

-- Keep each additional check in its original positive lifecycle case.
-- Mutate copies so the retained prefix and closed pair stay intact.
local function check_passive(m,scenario,a)
    local changed=clone(scenario)
    changed.Selection=clone(scenario.Selection)
    changed.Selection.Mode="Full"
    assert(not m.plan.passive(changed,a),"Full selection supplied a passive contact request")
    local assignment=clone(a)
    changed.Selection=clone(scenario.Selection)
    changed.Selection.SlotReviewRef,assignment.SlotReviewRef=" "," "
    assert(not m.plan.passive(changed,assignment),"accepted empty slot references")
    changed.Selection=scenario.Selection
    changed.Plan=clone(scenario.Plan)
    changed.Plan.ClientA=clone(scenario.Plan.ClientA)
    assignment.SlotReviewRef=a.SlotReviewRef
    changed.Plan.ClientA.Sha256,assignment.ScriptSha256=nil,nil
    local passive,reason=m.plan.passive(changed,assignment)
    assert(not passive and reason=="exact script binding","accepted missing script digests")
end

local function check_slots(m,s)
    local changed=clone(s)
    changed.prefix={s.Rows[2]}
    assert(prefix(m,changed,"slot")=="match original A:1","substituted Host prefix")
    changed.prefix=s.prefix
    changed.Header=clone(s.Header)
    changed.Header.kind="capture"
    assert(prefix(m,changed,"slot")=="Host header identity","substituted Host header")
    changed.Header.kind,changed.Header.schemaVersion=s.Header.kind,2
    assert(prefix(m,changed,"slot")=="Host header identity","substituted Host schema")
    changed.Header=s.Header
    changed.Registration=clone(s.Registration)
    for _,field in ipairs({"RunId","Participant","SlotReviewRef"}) do
        changed.Registration.A=clone(s.Registration.A)
        changed.Registration.A[field]="different"
        assert(prefix(m,changed,"slot")=="match original A:1","substituted registration "..field)
    end
    changed.Registration.A=clone(s.Registration.A)
    changed.prefix={clone(s.prefix[1])}
    changed.prefix[1].player,changed.Registration.A.Player=s.Selection.PlayerB,s.Selection.PlayerB
    assert(prefix(m,changed,"slot")=="match original A:1","substituted selected player")
    changed.prefix=s.prefix
    changed.Registration.A=s.Registration.A
    changed.Rows={s.Rows[1],s.Rows[2],s.Rows[2]}
    assert(projections(m,changed,"slot")=="exactly two original closed slots","accepted extra closed slot")
    changed.Rows={s.Rows[1],clone(s.Rows[2])}
    changed.Registration.B=clone(s.Registration.B)
    local b,retained=changed.Rows[2],changed.Registration.B
    b.sequence,retained.SlotSequence=s.Rows[1].sequence,s.Rows[1].sequence
    assert(projections(m,changed,"slot")=="closed slot order","accepted equal slot sequences")
    b.sequence,retained.SlotSequence=s.Rows[2].sequence,s.Registration.B.SlotSequence
    b.tick,retained.SlotTick=s.Rows[1].tick-1,s.Rows[1].tick-1
    assert(projections(m,changed,"slot")=="closed slot order","accepted reversed slot ticks")
end

local function check_connected(m,s)
    local closure=clone(s)
    closure.early=clone(s.early)
    closure.early.OriginalA=clone(s.early.OriginalA)
    closure.early.OriginalA.Process=tostring(s.early.OriginalA.Process)
    assert(projections(m,closure,"peer","closed",false)=="early original assignment",
        "accepted the original early A process as a numeric string")
    local changed,client,fact=clone(s),clone(s.prefixClient),clone(s.prefix[1])
    changed.Registration=clone(s.Registration)
    local a,row=clone(s.Registration.A),clone(client.PeerRows[1])
    changed.Registration.A,client.PeerRows=a,{row}
    row.elapsedNs,row.localEntity,row.localId,fact.remoteId=0,0,0,0
    a.ConnectedElapsedNs,a.ConnectedLocalEntity,a.ConnectedLocalId="u64:0","u64:0","u64:0"
    assert(not peer(changed,1,client,fact),"rejected zero Connected coordinates")
    row.sequence,a.ConnectedSequence=0,0
    assert(peer(changed,1,client,fact)=="occurrence differs: sequence","accepted a zero Connected sequence")
end

function review(m,s,mode,expected,phase,reopen)
    local opening=s.retainedPrefix or s
    local scenario,problem=selection(opening,m,mode)
    if phase=="closed" then assert(scenario,"closed case failed during scenario selection") end
    if not scenario then return problem end
    if mode~="scenario" then
        local why=prefix(m,opening,mode)
        if phase=="closed" then assert(not why,"closed case failed in A prefix: "..tostring(why)) end
        if why then return why end
    end
    local reason,request=request_b(opening,m,scenario)
    if phase=="closed" then assert(not reason,"closed case failed before B request") end
    if reason then return reason end
    assert(request.passive=="B:1" and request.slot==2 and not s.OriginalA.Movement and not s.OriginalA.Baseline,
           "passive B incorrectly depends on movement")
    if mode=="scenario" and expected.phase=="early" then
        check_passive(m,scenario,s.OriginalA)
        return nil,request
    end
    if mode~="scenario" then
        local why,early=projections(m,s,mode,phase or expected.phase,reopen)
        if why or early then return why,early end
    end
    local refused,joined=lifetime(s)
    if refused then return refused end
    local failure,result=m.presenter.review(m,joined)
    if failure then return failure end
    assert(not s.Closure.Inputs.Evidence.QpcOrder.Domain.VerifiedSameBoot,"unexpected same-boot side effect")
    if mode=="slot" then
        check_slots(m,s)
        result.sequence=s.early.OriginalA.Fact.sequence
    end
    if mode=="peer" then
        check_connected(m,s)
        local early=s.early.OriginalPeer
        assert(early.ConnectedRef=="toy-original-connected-A" and s.early.OriginalA.Fact.tick==695,"original peer binding changed")
        result.sequence,result.localId,result.localEntity=early.sequence,early.localId,early.localEntity
    end
    if mode=="caller" then
        local _,lines=request.script:gsub("\n","")
        result.lines,result.passive=lines,request.passive
    end
    return nil,result
end

local function consume(cursor,record,target)
    while #cursor.queue>0 do
        cursor.line=cursor.line+1
        local line=table.remove(cursor.queue,1)
        local epoch,tick,baseline=line:match("^client_observation local_us=%d+ epoch=(%d+) tick=(%d+) body_id=%d+ .+ baseline=(%a+)$")
        if epoch then
            if tonumber(epoch)~=record.epoch or baseline~="false" then return nil,"changed epoch or repeated baseline" end
            if tonumber(tick)>=target then
                return {tick=tonumber(tick),epoch=tonumber(epoch),process=record.process,line=cursor.line}
            end
        end
    end
end

function coverage(spec)
    local cursor,record={line=spec.firstLine,queue={}},{process=spec.process,epoch=2}
    assert(#spec.ticks==4 and spec.target==1110,"incomplete coverage fixture")
    for i,tick in ipairs(spec.ticks) do
        cursor.queue[1]=string.format("client_observation local_us=1 epoch=%d tick=%d body_id=17 position_mm=[-50, 0, 0] owner=Some(71) revision=12 contacts=2 baseline=false",spec.epochs[i],tick)
        local seen,reason=consume(cursor,record,spec.target)
        if i==1 then assert(not seen and not reason,"accepted a lagging original")
        elseif i==4 then assert(not seen and reason=="changed epoch or repeated baseline","accepted an epoch change")
        else
            assert(seen and seen.tick==tick and seen.epoch==2 and seen.process==12 and seen.line==3+i,"lost original coordinates")
        end
    end
    return true
end
