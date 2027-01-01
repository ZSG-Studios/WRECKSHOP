-- Write one synthetic A and B encounter in the shapes the Host, clients and
-- presenter emit. Run the production readers from those files to the closed join.
local pcall = import("lib.lua.pcall",{anonymous=true})
local json = import("core.base.json",{anonymous=true})

local body,cue = 17,51
local pids = {Host=119,A=131,B=132}

local function append(rows,row)
    row.sequence = #rows
    rows[#rows+1] = row
end

local function close(rows,footer)
    footer.kind,footer.attempted,footer.written,footer.droppedRecords = "end",#rows-1,#rows-1,0
    rows[#rows+1] = footer
end

local function jsonl(rows)
    local lines = {}
    for i,row in ipairs(rows) do lines[i] = json.encode(row,{pure=true}) .. "\n" end
    return table.concat(lines)
end

-- The Host stream up to A's slot, which is all that exists when A opens.
local function authority(selection,anchor)
    local rows = {{kind="authorityCapture",schemaVersion=1,runId=selection.Run,sessionId=selection.Session,
        process=selection.HostProcess}}
    append(rows,{kind="laneCommit",tick=anchor.ObservedTick,snapshotStatus="observed"})
    append(rows,{kind="gamePlayerSlot",peer=21,player=1,tick=698,epoch=1,slot=1,remoteId=23})
    return rows
end

-- The rest follows the reviewed vector. The JSON decoder returns its numbers as
-- floats, but the Host writes integers. Returns each tick's position and hits.
local function finish_authority(rows,vector,t)
    append(rows,{kind="gamePlayerSlot",peer=22,player=2,tick=699,epoch=2,slot=2,remoteId=24})
    local lane,x = {},-100
    for _,span in ipairs(vector.physical) do
        local xmm,hits = math.floor(span[3]),math.floor(span[4])
        for tick=t+math.floor(span[1]),t+math.floor(span[2]) do
            if tick == t+103 then
                append(rows,{kind="validatedWorkerReply",tick=tick,contactAck=true,
                    contact={cueId=cue,beginTick=t+102,bodyId=body}})
                append(rows,{kind="committedCue",tick=tick,id=cue})
                append(rows,{kind="publishCue",tick=tick,id=cue,peer=21,epoch=1})
                append(rows,{kind="publishCue",tick=tick,id=cue,peer=22,epoch=2})
            end
            append(rows,{kind="laneCommit",tick=tick,snapshotStatus="observed",beforeXMm=x,afterXMm=xmm,
                contacts=hits,began=span[6] == "begin",ended=span[6] == "exit",overlapping=span[5],
                snapshot={bodyId=body,owner=1,positionMm={xmm,0,0},contacts=hits}})
            x = xmm
            lane[tick] = {x=x,hits=hits}
        end
    end
    append(rows,{kind="hostStop",tick=t+110,appExitCode=0})
    close(rows,{complete=true,stopComplete=true,incompleteTicks=0,workerTelemetryDrops=0,lastTick=t+110})
    return lane
end

local function capture(selection,role,script)
    local first = role == "A"
    local rows = {{kind="capture",schemaVersion=1,role="client",runId=selection.Run,sessionId=selection.Session,
        process=first and 31 or 32}}
    if first then
        append(rows,{kind="gameScriptLoaded",elapsedNs=1,hostProcess=selection.HostProcess,sha256=script.Sha256})
    end
    append(rows,{kind="gamePeerConnected",elapsedNs=2,localId=first and 23 or 24,localEntity=first and 33 or 34})
    return rows
end

local function input_links(rows,script)
    local count = 0
    for target in script:gmatch("%d+ (%d+) %a+\n") do
        count = count+1
        append(rows,{kind="link",phase="input",elapsedNs=2+count,epoch=1,inputSequence=count,tick=tonumber(target)})
    end
end

-- The same lines that the client session and the presenter print.
local function client_log(selection,script,vector,lane,t,role)
    local epoch = role == "A" and 1 or 2
    local lines = {}
    local function observe(tick,baseline)
        local at = lane[tick] or {x=-100,hits=0}
        lines[#lines+1] = string.format("client_observation local_us=%d epoch=%d tick=%d body_id=%d " ..
            "position_mm=[%d, 0, 0] owner=%s revision=%d contacts=%d baseline=%s",tick,epoch,tick,body,at.x,
            baseline and "None" or "Some(1)",baseline and 0 or 1,at.hits,tostring(baseline))
    end
    local base = role == "A" and 700 or 1024
    observe(base,true)
    lines[#lines+1] = string.format("client_view phase=movement local_us=%d epoch=%d tick=%d body_id=%d",
        base,epoch,base,body)
    if role == "A" then
        local sequence = 0
        for after,target,action in script.Bytes:gmatch("(%d+) (%d+) (%a+)\n") do
            sequence = sequence+1
            observe(tonumber(after),false)
            lines[#lines+1] = string.format("client_input local_us=%d epoch=1 sequence=%d confirmed_tick=%s " ..
                "target_tick=%s action=%s",tonumber(after),sequence,after,target,action)
        end
    end
    observe(t+103,false)
    lines[#lines+1] = string.format("client_cue local_us=%d epoch=%d tick=%d id=%d",t+103,epoch,t+103,cue)
    observe(t+110,false)

    local function counter(raw)
        return string.format('{"raw":%d,"lower":%d,"upper":%d}',raw,raw-1,raw+1)
    end
    local digest,offer = "null","null"
    if role == "A" then
        local octets = {}
        for pair in script.Sha256:gmatch("%x%x") do octets[#octets+1] = tostring(tonumber(pair,16)) end
        digest = "[" .. table.concat(octets,", ") .. "]"
        local first = t+vector.blocks[1][1]
        offer = string.format('{"after_tick":%d,"confirmed_tick":%d,"intent":{"epoch":1,"sequence":1,' ..
            '"target_tick":%d,"action":"Take"},"counter":%s,"writer_returned":true}',
            first-vector.lead,first-vector.lead,first,counter(3000))
    end
    lines[#lines+1] = string.format('client_d29_presenter_v1 {"result":{"Ok":null},"receipt":{' ..
        '"binding":{"run":%d,"session":%d,"windows_instance":%d,"host_process":%d,"client_process":%d,' ..
        '"role":"%s","attempt":1,"script_sha256":%s},"frequency":10000000,"baseline":{"epoch":%d,' ..
        '"state":{"tick":%d,"body_id":%d,"position_mm":[-100, 0, 0],"owner":null,"revision":0,"contacts":0},' ..
        '"view_installed":true,"counter":%s},"first_offer":%s,"additional_baselines":0}}',
        selection.Run,selection.Session,selection.WindowsInstance,pids.Host,pids[role],role,digest,epoch,
        base,body,counter(role == "A" and 1000 or 2000),offer)
    return table.concat(lines,"\n") .. "\n"
end

-- The launcher and clock records that the lifetime join reads.
local function lifetimes(selection,anchor,closed,capture_ref)
    local lifetime = {RunId=selection.RunId,Run=selection.Run,Session=selection.Session,CaptureRef=capture_ref,
        ReviewRef="lifetimes",LauncherRef="lifetimes/Participants",ScopeRef="lifetimes/Clock",
        StartRef="lifetimes/StartOrder",ContinuityRef="lifetimes/Continuity",TerminalRef="Host/terminal.json",
        DrainRef="Host/terminal.json/capture_status",Children={}}
    local scope = {RunId=selection.RunId,Run=selection.Run,Session=selection.Session,CaptureRef=capture_ref,
        LifetimeReviewRef=lifetime.ReviewRef,LauncherRef=lifetime.LauncherRef,ScopeRef=lifetime.ScopeRef,
        Platform="Windows",Clock="QPC",ObservationRef="contact-clock/clock-start.json",
        DomainRef=selection.QpcDomainRef,WindowsInstance=selection.WindowsInstance,Captures={}}
    local function child(who,role,process,ref)
        lifetime.Children[who] = {Participant=who,Process=process,NativePid=pids[role],CaptureRef=ref,
            LauncherRef=lifetime.LauncherRef,StartRef=role .. "/running.json",TerminalRef=role .. "/terminal.json",
            DrainRef=role .. "/terminal.json/capture_status",IncarnationRef=role .. "/exit.json/birthId"}
        scope.Captures[who] = ref
    end
    child("Host","Host",selection.HostProcess,anchor.HostObservationRef)
    for _,role in ipairs({"A","B"}) do
        local registration = closed[role].Registration
        child(role .. ":1",role,registration.Process,registration.ClientCaptureRef)
    end
    return lifetime,scope
end

function check(ctx,row,spec,work)
    assert(row.id == "contact-join" and spec.id == row.id,"Wrong contact join fixture")
    local opts = {rootdir=ctx.root,anonymous=true}
    local core = import("tools.pipeline.core.data",opts)
    local gameplay = path.join(ctx.root,"tools/pipeline/domains/gameplay")
    local data = import("tools.pipeline.domains.gameplay.session.identity",opts).codec(gameplay,core)
    local plan = import("tools.pipeline.domains.gameplay.contact.plan",opts)
    local sources = import("tools.pipeline.domains.gameplay.session.sources",opts)
    local originals = import("tools.pipeline.domains.daybreak.contact_originals",opts)
    local inputs = import("tools.pipeline.domains.launch.contact_inputs",opts)

    work = path.absolute(work)
    local function write(leaf,raw)
        local file = path.join(work,leaf)
        io.writefile(file,raw,{encoding="binary"})
        return {Path=file,Sha256=sources.digest(raw)}
    end
    -- Later readers see each document only after the production codec wrote it.
    local function document(leaf,value)
        local file = path.join(work,leaf)
        data.write(file,value)
        return function() return data.read(file) end
    end

    local vector = plan.vector()
    local host_file = path.join(work,"Host.trace.jsonl.authority.jsonl")
    local selection = {Mode="ContactDenial",Addon="movement-rust",RunId="synthetic-91",Run=91,Session=92,
        HostProcess=19,PlayerA=1,PlayerB=2,WindowsInstance=99,StartupRef="setup",OwnerReleaseRef="owner",
        SlotReviewRef="slot-review",QpcDomainRef="Windows/QPC/synthetic",VectorSha256=vector.originalSha256}
    local anchor = {RunId=selection.RunId,Run=91,Session=92,HostProcess=19,ObservedTick=697,AnchorTick=1000,
        HostObservationRef=host_file .. ":2"}
    local t = anchor.AnchorTick
    local scenario,why = plan.caller(selection,anchor)
    assert(scenario,why)
    local script = scenario.Plan.ClientA
    local script_ref = write(script.FileName,script.Bytes)

    -- Register A from the live prefixes, before B exists.
    local function record(role,process,leaf)
        return {role=role,attempt=1,run=91,session=92,identity=process,pid=pids[role],
            native_capture="native-" .. role,capture=path.join(work,leaf)}
    end
    local host = record("Host",19,"Host.trace.jsonl")
    host.authority = host_file
    local owner = {obs={data=data},selection=selection,scenario=scenario,
        records={Host=host,A=record("A",31,"A.trace.jsonl")}}
    local host_rows = authority(selection,anchor)
    local captures = {A=capture(selection,"A",script),B=capture(selection,"B")}
    write("Host.trace.jsonl.authority.jsonl",jsonl(host_rows))
    write("A.trace.jsonl",jsonl(captures.A))
    local first = assert(originals.read(owner,"A",false),"Original A was not registered")
    local opening = document("contact-a-original.json",{Script=script_ref,
        Authority=write("contact-opening-authority.jsonl",first.AuthorityPrefix),
        Capture=write("contact-opening-A.jsonl",first.CapturePrefix),
        Registration=first.Registration,OriginalA=first.OriginalA})
    local passive = sources.contact_originals(data,selection,anchor,opening())
    assert(passive.Role == "B" and passive.Player == 2,"Original A did not admit passive B")

    -- Close every stream, then project and join the encounter.
    owner.records.B = record("B",32,"B.trace.jsonl")
    local lane = finish_authority(host_rows,vector,t)
    input_links(captures.A,script.Bytes)
    local pending = {Selection=selection,Anchor=anchor,Script=script_ref,Baselines={},
        Authority=write("Host.trace.jsonl.authority.jsonl",jsonl(host_rows))}
    for _,role in ipairs({"A","B"}) do
        close(captures[role],{})
        local log = client_log(selection,script,vector,lane,t,role)
        local entry = {Capture=write(role .. ".trace.jsonl",jsonl(captures[role])),
            Log=write(role .. ".stdout.log",log)}
        pending[role] = entry
        entry.Registration = assert(originals.read(owner,role,true),"Missing closed original " .. role).Registration
        pending.Baselines[role] = {baseline=true,line=1,originalRef=entry.Log.Path .. ":1",
            originalRaw=log:match("^[^\n]+"),process=entry.Registration.Process,
            tick=role == "A" and 700 or 1024,epoch=entry.Registration.Epoch}
    end
    pending = document("contact-closed-pending.json",pending)()
    local journal = sources.journal(jsonl(host_rows),data,selection.Session,selection.HostProcess,true,selection.Run)
    local external = {RunId=selection.RunId,Run=91,Session=92,HostProcess=19,
        HostObservationRef=anchor.HostObservationRef,AnchorTick=t,BodyId=body,
        DeniedBeginRef="authority:" .. journal.commits[t+63].sequence,
        RestoredBeginRef="authority:" .. journal.commits[t+102].sequence,
        DeniedReadRef="denied-read",RestoredReadRef="restored-read",CueCoverageRef="cue-coverage"}
    local closed = {CaptureRef="contact-closed-pending.json",Authority=pending.Authority,Script=pending.Script,
        A=pending.A,B=pending.B,Inputs=inputs.project(data,pending,external)}
    closed.Lifetime,closed.SharedScope = lifetimes(selection,anchor,closed,closed.CaptureRef)
    local retained = document("contact-closed-original.json",closed)

    local result = sources.contact_originals(data,selection,anchor,opening(),retained())
    local order = result.CausalEvidence
    assert(result.Mode == "ContactDenial" and result.CaptureRef == closed.CaptureRef and
        result.GuestVerdict == "Missing-Daybreak" and #result.Physical.Authority == 52 and
        #result.Physical.Cues == 3 and order.evidence == "JoinedWindowsQpcOriginalStreams" and
        order.baselineLower == 999 and order.bootstrap == 2001 and order.offer == 2999 and order.offerUpper == 3001,
        "Wrong joined contact result")

    -- Each refusal starts from the accepted documents and changes one fact.
    local refusals = {
        {"foreign or incomplete presenter binding",function(_,last)
            last.Lifetime.Children["A:1"].NativePid = 133
        end},
        {"foreign or incomplete presenter binding",function(_,last)
            last.Lifetime.Children.Host.NativePid = 133
        end},
        {"Connected reference differs",function(_,last) last.B.Registration.ConnectedRef = nil end},
        {"Connected reference differs",function(open) open.Registration.ConnectedRef = nil end}
    }
    for i,refusal in ipairs(refusals) do
        local open,last = opening(),retained()
        refusal[2](open,last)
        local ok,reason = pcall(sources.contact_originals,data,selection,anchor,open,last)
        assert(not ok and tostring(reason):find(refusal[1],1,true),
            "Wrong contact refusal " .. i .. ": " .. tostring(reason))
    end
    -- Give each negative its own pinned copy. Keep the accepted log intact.
    local function presenter_refusal(role,name,reason,change)
        local open,last = opening(),retained()
        local original = sources.read(last[role].Log.Path,last[role].Log.Sha256,false,67108864)
        local first = assert(original:find("client_d29_presenter_v1 ",1,true))
        assert(first > 1 and original:sub(first-1,first-1) == "\n","Wrong fixture presenter line")
        local prefix,line = original:sub(1,first-1),original:sub(first)
        assert(line:match("^client_d29_presenter_v1 [^\n]+\n$"),"Expected one terminal fixture presenter line")
        last[role].Log = write("presenter-" .. role .. "-" .. name .. ".log",prefix .. change(line))
        local ok,problem = pcall(sources.contact_originals,data,selection,anchor,open,last)
        assert(not ok and tostring(problem):find(reason,1,true),
            "Wrong original presenter refusal " .. role .. "/" .. name .. ": " .. tostring(problem))
    end
    for _,role in ipairs({"A","B"}) do
        presenter_refusal(role,"missing","missing original presenter result",function() return "" end)
        presenter_refusal(role,"duplicate","malformed or duplicate original presenter return",
            function(line) return line .. line end)
    end
    presenter_refusal("A","late-after-tick","Unavailable original A first offer and passive B.",function(line)
        local changed,count = line:gsub('("after_tick":)(%d+)',function(key,tick)
            return key .. (tonumber(tick)+1)
        end)
        assert(count == 1,"Expected one original after_tick")
        return changed
    end)
    return {result="pass",unit=row.id,positive=1,refusals=#refusals+5}
end
