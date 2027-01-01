-- Pure projection of independently retained ContactDenial originals. The
-- caller supplies a single session.identity codec for metadata and all rows.
-- No launch, ownership, same-boot authentication or guest decision occurs here.
local dir=os.scriptdir()
local opt={rootdir=dir,anonymous=true}
local plan=import("plan",opt)
local life=import("lifecycle",opt)
local presenter=import("presenter",opt)
local order=import("order",opt)
local physical=import("physical",opt)
local null=import("core.base.json",{anonymous=true}).purenull
local src=import("sources",{rootdir=path.join(dir,"../session"),anonymous=true})
local ids=import("identity",{rootdir=path.join(dir,"../session"),anonymous=true})

local function complete(raw)
    assert(type(raw)=="string" and #raw>0 and raw:sub(-1)=="\n","incomplete ContactDenial stream")
    return raw
end

local function occurrence(n)
    if type(n)=="number" then return n==0 or src.positive(n) end
    local raw=type(n)=="table" and n[false]
    return type(raw)=="string" and raw:match("^[1-9]%d*$") and
        (#raw<20 or (#raw==20 and raw<="18446744073709551615"))
end

local function slot(r)
    for _,key in ipairs({"peer","player","tick","epoch","slot","remoteId"}) do
        assert(occurrence(r[key]) and (key=="remoteId" or r[key]~=0),"invalid native slot "..key)
    end
    return r
end

local function client_capture(data,scenario,role,raw,registration,closed)
    local rows=src.rows(complete(raw),data)
    local h,sel=rows[1],scenario.Selection
    assert(h.kind=="capture" and h.schemaVersion==1 and h.role=="client" and h.runId==sel.Run and
        h.sessionId==sel.Session and h.process==registration.Process and src.positive(h.process),
        "foreign original ContactDenial client")
    local links,connected,loaded={}
    if closed then
        local footer=rows[#rows]
        assert(footer.kind=="end" and footer.droppedRecords==0 and footer.attempted==#rows-2 and
            footer.written==footer.attempted,"incomplete original client capture")
    end
    for i=2,#rows-(closed and 1 or 0) do
        local r=rows[i]
        assert(r.sequence==i-1 and occurrence(r.elapsedNs) and (r.kind=="gameScriptLoaded" or
            r.kind=="gamePeerConnected" or r.kind=="link" or r.kind=="frame"),
            "ambiguous, missing or reordered original client occurrence")
        if r.kind=="gameScriptLoaded" then
            assert(role=="A" and not loaded and not connected and r.hostProcess==sel.HostProcess and
                r.sha256==scenario.Plan.ClientA.Sha256,"foreign or duplicate loaded script")
            loaded=r
        elseif r.kind=="gamePeerConnected" then
            assert(not connected and occurrence(r.localId) and occurrence(r.localEntity),
                "ambiguous original Connected occurrence")
            connected=r
        elseif r.kind=="link" then
            assert(r.phase=="input" or r.phase=="clientConfirmed","unexpected original client link")
            if r.phase=="input" then
                assert(role=="A","passive B has recorded input")
                links[#links+1]=r
            end
        end
    end
    assert(connected and (role=="B" or loaded),"missing original Connected or loaded script observation")
    for _,key in ipairs({"Peer","Epoch","SlotTick","SlotSequence","ConnectedSequence",
        "ConnectedElapsedNs","ConnectedLocalEntity","ConnectedLocalId"}) do
        assert(occurrence(registration[key]),"invalid native registration "..key)
    end
    return {Header=h,CaptureRef=registration.ClientCaptureRef,ConnectedRef=registration.ConnectedRef,
        PeerRows={connected},ScriptLoaded=loaded,Inputs=links}
end

-- opening retains complete lines through the original A assignment, before B.
-- A later closure cannot replace that input with a reconstructed slot.
local function original(data,selection,anchor,opening)
    local scenario,why=plan.caller(selection,anchor)
    assert(scenario,why)
    local v=plan.vector()
    v.script,v.scriptSha256=scenario.Plan.ClientA.Bytes,scenario.Plan.ClientA.Sha256
    assert(opening.Script==v.script and src.digest(opening.Script)==v.scriptSha256,
        "original A script differs from anchored bytes")
    local rows=src.rows(complete(opening.Authority),data)
    local s={Selection=selection,Anchor=anchor,Header=rows[1],Registration={A=opening.Registration},
        OriginalA=opening.OriginalA,prefix={}}
    local observed
    for i=2,#rows do
        local r=rows[i]
        assert(r.sequence==i-1 and r.kind~="end" and r.kind~="hostStop" and r.kind~="authorityCapture",
            "missing or closed original Host prefix")
        if r.kind=="laneCommit" and r.tick==anchor.ObservedTick then
            assert(not observed and #s.prefix==0 and r.snapshotStatus=="observed",
                "missing, ambiguous or late original Host observation")
            observed=r.sequence
        elseif r.kind=="gamePlayerSlot" then
            s.prefix[#s.prefix+1]=slot(r)
        end
    end
    assert(observed and #s.prefix==1 and occurrence(s.prefix[1].remoteId),"missing Host observation or A slot")
    s.prefixClient=client_capture(data,scenario,"A",opening.Capture,opening.Registration,false)
    s.early=life.original(s,v)
    local passive,reason=plan.passive(scenario,s.OriginalA)
    assert(passive,reason)
    return scenario,passive,s,v
end

function prefix(data,selection,anchor,opening)
    local _,passive,s=original(data,selection,anchor,opening)
    return passive,s.early
end

local function read_client(data,entry)
    local lines=src.lines(complete(entry.Log))
    local client=src.client(lines,data)
    local function read(line)
        if line:find("client_d29_presenter_v1",1,true)==1 then
            local payload=line:match("^client_d29_presenter_v1 (.+)$")
            assert(payload and not client.presenter,"malformed or duplicate original presenter return")
            client.presenter=data.decode(payload,"original ContactDenial presenter")
        end
    end
    for _,line in ipairs(lines) do read(line) end
    if entry.Presenter then
        local separate=src.lines(complete(entry.Presenter))
        assert(#separate==1 and not client.presenter,"ambiguous presenter source")
        read(separate[1])
    end
    assert(client.presenter,"missing original presenter result")
    return client
end

local function inputs(scenario,role,client,links)
    if role=="B" then
        assert(#client.inputs==0,"passive B offered input")
        return
    end
    local count=0
    for after,target,action in scenario.Plan.ClientA.Bytes:gmatch("(%d+) (%d+) (%a+)\n") do
        count=count+1
        local input,link=client.inputs[count],links[count]
        assert(input and input.sequence==count and input.confirmedTick>=tonumber(after) and
            input.targetTick==tonumber(target) and input.action==action and link and link.epoch==input.epoch and
            link.inputSequence==input.sequence and link.tick==input.targetTick,"missing or substituted A input")
    end
    assert(count==12 and #client.inputs==count and #links==count,"wrong anchored A input count")
end

function review(data,selection,anchor,opening,closed)
    local scenario,_,s,v=original(data,selection,anchor,opening)
    assert(closed.Authority:sub(1,#opening.Authority)==opening.Authority and
        closed.A.Capture:sub(1,#opening.Capture)==opening.Capture and closed.Script==opening.Script and
        closed.A.Registration.SlotWitnessRef==opening.Registration.SlotWitnessRef and
        (closed.B.Script==nil or closed.B.Script==null) and
        (closed.B.Registration.ScriptSha256==nil or closed.B.Registration.ScriptSha256==null),
        "closed originals differ from A prefix or passive B")
    local f=closed.Inputs
    local b,e=f.Binding,f.Evidence
    assert(f.Anchor.ObservedTick==anchor.ObservedTick and b.Run==selection.Run and b.Session==selection.Session and
        b.HostProcess==selection.HostProcess and b.Roles.A.Process==opening.OriginalA.Process and
        e.SlotReviewRef==selection.SlotReviewRef and
        closed.SharedScope.WindowsInstance==selection.WindowsInstance and
        data.is_array(f.Baselines) and #f.Baselines==2 and f.Baselines[1].SourceRef~=f.Baselines[2].SourceRef and
        data.is_array(f.Scripts) and #f.Scripts==1 and f.Scripts[1].Participant=="A:1" and
        f.Scripts[1].Bytes==closed.Script and f.Scripts[1].Sha256==scenario.Plan.ClientA.Sha256,
        "foreign or incomplete original encounter binding")
    local j=src.journal(complete(closed.Authority),data,selection.Session,selection.HostProcess,true,selection.Run)
    assert(j.header.runId==selection.Run,"wrong ContactDenial run")
    s.Header,s.Rows,s.Clients,s.Closure=j.header,{},{},closed
    for _,r in ipairs(j.rows) do
        if r.kind=="gamePlayerSlot" then s.Rows[#s.Rows+1]=slot(r) end
    end
    local clients={}
    for i,role in ipairs({"A","B"}) do
        local entry,base,who,lines=closed[role],f.Baselines[i],b.Roles[role],e.OriginalLines[role]
        s.Registration[role]=entry.Registration
        s.Clients[role]=client_capture(data,scenario,role,entry.Capture,entry.Registration,true)
        local client=read_client(data,entry)
        inputs(scenario,role,client,s.Clients[role].Inputs)
        clients[role]=client
        local raw=client.baseline
        assert(who.Role==role and who.Attempt==1 and who.Player==selection["Player"..role] and
            base.Participant==role..":1" and base.RunId==selection.RunId and base.Original==true and
            base.Eligible==true and base.Epoch==raw.epoch and raw.epoch==who.Epoch and
            base.Process==who.Process and base.Tick==raw.tick and
            who.BaselineTick==raw.tick and raw.tick<=scenario.Plan.FirstOfferTick and b.BodyId==raw.bodyId and
            base.BodyId==ids.decimal(raw.bodyId) and physical.matches_original_line(raw,base.Line) and
            physical.matches_original_line(raw,lines.BaselineLine) and
            lines.Process==who.Process and lines.Epoch==raw.epoch and type(base.SourceRef)=="string" and
            base.SourceRef:match("%S"),"original baseline or retained line differs")
    end
    local joined=life.closed(s,v)
    presenter.native(data,scenario,joined,clients)
    local causal=order.native(joined.Inputs,scenario.Plan)
    local result=physical.native(data,v,scenario.Plan,joined.Inputs,j,clients)
    return {Mode="ContactDenial",CaptureRef=closed.CaptureRef,Plan=scenario.Plan,Physical=result,
        CausalEvidence=causal,GuestVerdict="Missing-Daybreak"}
end
