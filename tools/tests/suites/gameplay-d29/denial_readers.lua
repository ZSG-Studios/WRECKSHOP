-- Run the closed AddonDenial and Full viewer readers on producer-shaped rows.
-- Ticks, processes, request numbers and lane steps follow the retained Full run
-- of 2026-12-29. The denial and worker loss were added to that timeline, and
-- idle movement before the disabled addon is reduced to one held position.
local anchor, final = 3485, 5345
local session, host = "639341386182508666", "639341386182508667"
local peers = {A="4294967032", B="4294967030"}
local begin, deadline, visible = anchor+1361, anchor+1376, anchor+1469
local interrupted, recovered = anchor+1765, anchor+1850
local controls = {
    {"addon-disabled",1111,"nativeHostOperation"},
    {"movement-denied",1178,"nativeHostOperation"},
    {"position-hidden",1262,"nativeHostOperation"},
    {"contact-hidden",1342,"nativeHostOperation"},
    {"grants-restored",1384,"nativeHostOperation"},
    {"expired-generation",1513,"armedHostValidatorFixture"},
    {"bad-second-command",1597,"armedHostValidatorFixture"},
    {"bad-worker-reply",1677,"armedHostValidatorFixture"},
    {"worker-interrupted",1757,"armedOwnedWorkerLoss",2},
    {"fresh-worker-control",1822,"recoveryReady",3}
}
local refused = {[anchor+1600]="bad-second-command", [anchor+1680]="bad-worker-reply"}

local function moves()
    local result = {[anchor+1280]=10, [anchor+1360]=10, [anchor+1361]=10, [recovered]=10}
    for offset=1440,1455 do result[anchor+offset] = 10 end
    return result
end

local function state(position, owner, revision, contacts)
    return string.format('{"bodyId":1,"positionMm":[%d, 0, 0],"owner":%d,"revision":%d,"contacts":%d}',
        position, owner, revision, contacts)
end

local function completion(incarnation, pid, sequence, request, tick, direction, position, contact, ack)
    return string.format('{"schemaVersion":1,"kind":"worker_completion","incarnation":%d,"pid":%d,"sequence":%d,' ..
        '"requestId":"%d","requestTick":%d,"outcome":"reply","direction":%d,"steps":%d,"hits":1,"contactAck":%d,' ..
        '"requestXmm":%d,"requestContact":%d,"instanceId":"%d","loadedModuleSha256":"%s"}',
        incarnation, pid, sequence, request, tick, direction, sequence+212, ack, position, contact,
        incarnation, string.rep("5e",32))
end

-- Build the Host journal, worker streams and client logs in producer order.
-- FullDisplay delivers one cue to A. AddonDenial withholds the contact itself.
local function timeline(display, change)
    local out = {journal={}, workers={[2]={},[3]={}}, clients={A={},B={}}, marks={}}
    local count = 0
    local function emit(kind, fields, ...)
        count = count+1
        table.insert(out.journal, string.format('{"sequence":%d,"kind":"%s",', count, kind) ..
            string.format(fields, ...) .. "}")
        return count
    end
    local function observe(role, tick, position, owner, revision, contacts, baseline)
        table.insert(out.clients[role], string.format("client_observation local_us=%d epoch=%d tick=%d body_id=1 " ..
            "position_mm=[%d, 0, 0] owner=Some(%d) revision=%d contacts=%d baseline=%s",
            tick*16667, role=="A" and 1 or 2, tick, position, owner, revision, contacts, tostring(baseline)))
        if baseline then
            table.insert(out.clients[role], string.format("client_view phase=movement local_us=%d epoch=%d tick=%d body_id=1",
                tick*16667+90, role=="A" and 1 or 2, tick))
        end
    end
    local function cue(role, tick, id)
        table.insert(out.clients[role], string.format("client_cue local_us=%d epoch=%d tick=%d id=%d",
            tick*16667+60, role=="A" and 1 or 2, tick, id))
    end
    local function publish_cue(tick, id)
        emit("committedCue", '"tick":%d,"id":%d', tick, id)
        emit("publishCue", '"peer":%s,"epoch":1,"tick":%d,"id":%d', peers.A, tick, id)
    end
    local step, position, revision, contacts, overlapping = moves(), -90, 54, 2, false
    emit("workerReady", '"incarnation":1,"workerPid":52872,"startupNs":232047400,"recoveryNs":null')
    for tick=1,final do
        local request = tick-1022
        local incarnation = tick>=anchor+1178 and tick<=interrupted and 2 or tick>=anchor+1784 and 3 or nil
        local pid = incarnation==2 and 36212 or 41744
        local owner = tick<4339 and 1 or 2
        local direction = step[tick] and 1 or 0
        if tick==anchor+1111 then
            emit("workerShutdown", '"incarnation":1,"workerPid":52872,"clean":true,"failure":null')
        elseif tick==anchor+1178 then
            emit("workerReady", '"incarnation":2,"workerPid":36212,"startupNs":235378700,"recoveryNs":null')
        elseif tick==anchor+1784 then
            out.marks.ready = emit("workerReady",
                '"incarnation":3,"workerPid":41744,"startupNs":231854100,"recoveryNs":231854100')
        end
        if tick==957 then emit("admittedPeer", '"peer":%s,"epoch":1,"player":1,"tick":957', peers.A) end
        if tick==3839 then emit("admittedPeer", '"peer":%s,"epoch":2,"player":2,"tick":3839', peers.B) end
        if tick==anchor+64 then
            -- The retained first encounter proves that ordinary cues stay legal.
            emit("worker", '"tick":%d,"requestTick":%d,"exchangeElapsedNs":141300,"workerPid":52872,"requestId":2593,' ..
                '"incarnation":1,"returnedRequestId":2593,"returnedIncarnation":1,"outcome":"reply","failure":null', tick, tick)
            emit("validatedWorkerReply", '"tick":%d,"requestId":2593,"incarnation":1,"direction":1,"contactAck":true,' ..
                '"contact":{"bodyId":1,"beginTick":%d,"cueId":1}', tick, tick-1)
            publish_cue(tick, 1)
        end
        if tick==interrupted then
            out.marks.qualification = emit("workerQualification", '"tick":%d,"requestId":%d,"requestedIncarnation":2,' ..
                '"incarnation":2,"workerPid":36212,"outcome":"exited","exitCode":1,"refusal":null,"failure":null,' ..
                '"osErrorKind":null', tick, request)
            out.marks.exchange = emit("worker", '"tick":%d,"requestTick":%d,"exchangeElapsedNs":1000200,"workerPid":36212,' ..
                '"requestId":%d,"incarnation":2,"returnedRequestId":null,"returnedIncarnation":null,' ..
                '"outcome":"unavailable","failure":null', tick, tick, request)
            out.marks.lost = emit("workerLost",
                '"incarnation":2,"workerPid":36212,"failure":{"kind":"exited","exitCode":1}')
        elseif incarnation then
            local acknowledged = display and tick==begin+1
            local sequence = emit("worker", '"tick":%d,"requestTick":%d,"exchangeElapsedNs":124200,"workerPid":%d,' ..
                '"requestId":%d,"incarnation":%d,"returnedRequestId":%d,"returnedIncarnation":%d,"outcome":"reply",' ..
                '"failure":null', tick, tick, pid, request, incarnation, request, incarnation)
            if tick==recovered then out.marks.recovered = sequence end
            local seen, contact = position, acknowledged and 1 or 0
            if not display and tick>=anchor+1262 and tick<anchor+1384 then seen = 0 end
            if change=="contact-word" and tick==begin+1 then contact = 1 end
            if change=="unmasked-position" and tick==anchor+1280 then seen = position end
            local rows = out.workers[incarnation]
            table.insert(rows, completion(incarnation, pid, #rows+1, request, tick, direction, seen, contact,
                acknowledged and 1 or 0))
            if not refused[tick] then
                emit("validatedWorkerReply", '"tick":%d,"requestId":%d,"incarnation":%d,"direction":%d,"contactAck":%s,' ..
                    '"contact":%s', tick, request, incarnation, direction, tostring(acknowledged), acknowledged and
                    string.format('{"bodyId":1,"beginTick":%d,"cueId":3}', change=="early-begin" and begin-1 or begin) or "null")
            end
            if acknowledged or (change=="host-cue" and tick==begin+1) then publish_cue(tick, 3) end
        end
        local before, began, ended = position, tick==begin, tick==anchor+1454
        if step[tick] then position, revision = position+step[tick], revision+1 end
        if began then contacts, overlapping = 3, true elseif ended then overlapping = false end
        local snapshot = state(position, owner, revision, contacts)
        if tick>=anchor+1178 then
            for _,role in ipairs({"A","B"}) do
                emit("publishState", '"peer":%s,"epoch":%d,"tick":%d,"state":%s', peers[role], role=="A" and 1 or 2, tick, snapshot)
            end
        end
        emit("laneCommit", '"tick":%d,"requestId":%s,"committedDirection":%s,"beforeXMm":%d,"afterXMm":%d,"contacts":%d,' ..
            '"began":%s,"ended":%s,"overlapping":%s,"snapshot":%s,"snapshotStatus":"observed"', tick,
            step[tick] and tostring(request) or "null", step[tick] and "1" or "null", before, position, contacts,
            tostring(began), tostring(ended), tostring(overlapping), snapshot)
        for _,role in ipairs({"A","B"}) do
            local first = role=="A" and 957 or 3839
            if tick==first or (role=="A" and tick==anchor+64) or tick==begin or tick==begin+1 or tick==deadline or tick==visible then
                observe(role, tick, position, owner, revision, contacts, tick==first)
            end
        end
        if tick==anchor+64 then cue("A", tick, 1) end
        if display and tick==begin+1 then
            cue("A", tick, 3)
            if change=="viewer-b-cue" then cue("B", tick, 3) end
        end
    end
    out.marks.stopped = emit("workerShutdown", '"incarnation":3,"workerPid":41744,"clean":true,"failure":null')
    emit("hostStop", '"tick":%d,"debt":0,"appExitCode":0,"sessionClosed":true,"endpointStopped":true,' ..
        '"workerAtAppExit":true,"workerShutdown":true', final)
    table.insert(out.journal, 1, string.format('{"kind":"authorityCapture","schemaVersion":1,"runId":%s,"sessionId":%s,"process":%s}',
        session, session, host))
    table.insert(out.journal, string.format('{"kind":"end","complete":true,"stopComplete":true,"attempted":%d,"written":%d,' ..
        '"droppedRecords":0,"incompleteTicks":0,"workerTelemetryDrops":0,"lastTick":%d}', count, count, final))
    local rows = out.workers[3]
    table.insert(rows, string.format('{"schemaVersion":1,"kind":"worker_footer","incarnation":3,"pid":41744,' ..
        '"attemptedRecords":%d,"writtenRecords":%d,"droppedRecords":0,"complete":true}', #rows, #rows))
    return out
end

local function text(rows) return table.concat(rows,"\n") .. "\n" end

local function modules(ctx)
    local dir = path.join(ctx.root,"tools/pipeline/domains/gameplay")
    local opt = {rootdir=dir, anonymous=true}
    local core = import("data",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true})
    return dir, opt, import("session.identity",opt).codec(dir,core), import("session.sources",opt)
end

local function denial(ctx, work, name, change)
    local dir, opt, data, src = modules(ctx)
    local logs = path.join(work,name)
    os.mkdir(logs)
    local built, pins, files = timeline(false,change), {}, {}
    local function save(leaf, raw)
        local file = path.join(logs,leaf)
        assert(not os.exists(file),"preserving denial fixture "..leaf)
        io.writefile(file,raw,{encoding="binary"})
        pins[leaf] = src.digest(raw)
        return raw
    end
    local journal_name = "host.trace.jsonl.authority.jsonl"
    local raw = save(journal_name,text(built.journal))
    files[path.join(logs,journal_name)] = pins[journal_name]
    save("worker.log.incarnation-2",text(built.workers[2]))
    save("worker.log.incarnation-3",text(built.workers[3]))
    save("host.stderr.log", string.format("host_validator_fixture control=expired-generation tick=5001 target=5005 " ..
        "sequence=48 refusal=Some(Stale)\nhost_validator_fixture control=bad-second-command tick=%d request=%d " ..
        "refusal=Reply unchanged=true\nhost_validator_fixture control=bad-worker-reply tick=%d request=%d " ..
        "refusal=Reply unchanged=true\n", anchor+1600, anchor+1600-1022, anchor+1680, anchor+1680-1022))
    for role,process in pairs({A="639341386182508669",B="639341386182508671"}) do
        local leaf = "client-" .. role:lower()
        save(leaf .. ".log",text(built.clients[role]))
        save(leaf .. ".trace.jsonl",text({
            string.format('{"kind":"capture","schemaVersion":1,"runId":%s,"sessionId":%s,"process":%s,"role":"client"}',
                session,session,process),
            string.format('{"kind":"link","sequence":1,"elapsedNs":80042445900,"phase":"clientConfirmed","epoch":%d,' ..
                '"inputSequence":null,"requestId":null,"tick":%d,"frame":5248}',role=="A" and 1 or 2,visible),
            '{"kind":"end","attempted":1,"written":1,"droppedRecords":0}'
        }))
    end

    local plans = path.join(dir,"plan")
    local plan = import("materialize",{rootdir=plans,anonymous=true})
    local stock,display,receipt,_,plan_pins = plan.load_inputs(plans)
    local original, projected = plan.project(stock,display,anchor,receipt,"AddonDenial")
    -- Decode every document with one codec, exactly as closed intake does.
    local documents = 0
    local function document(value)
        documents = documents+1
        local file = path.join(logs,"document-" .. documents .. ".json")
        data.write(file,value)
        return data.read(file)
    end
    local function wide(value) return data.decode(value,"fixture identity") end
    local receipts = data.array()
    for i,control in ipairs(controls) do
        local tick = anchor+control[2]
        if change=="early-restoration" and control[1]=="grants-restored" then tick = deadline end
        local file, sha = "connection-evidence/control-" .. i .. ".json", src.digest("control-" .. i)
        receipts[i] = {name=control[1],scope=control[3],tick=tick,notBeforeTick=tick-2,
            beforeTick=anchor+1040+80*i,requestOrdinal=i,receiptPath=file,receiptSha256=sha,evidenceId=file .. "@" .. sha,
            nativeEvidenceId=string.format("host-control-60412-%d-%d",i,tick),role="Host",attempt=1,process=wide(host),
            serverPid=60412,workerIncarnation=control[4] or 2}
    end
    local marks = built.marks
    local interruption = {hostProcess=wide(host),authorityLog=journal_name,process=wide("639341386182508673"),pid=36212,
        incarnation=2,controlTick=anchor+1757,evidenceId=receipts[9].evidenceId,requestId=interrupted-1022,
        requestTick=interrupted,qualificationSequence=marks.qualification,exchangeSequence=marks.exchange,
        lostSequence=marks.lost,replacementSequence=marks.ready,replacementIncarnation=3,
        replacementProcess=wide("639341386182508674"),replacementShutdownSequence=marks.stopped,
        recoveredExchangeSequence=marks.recovered}
    local launcher = document({runId="addon-denial-fixture",mode="Full",sessionId=wide(session),anchorTick=anchor,
        d29StartupBinding={ReviewRef="fixture-review",Case="AddonDenial",NativeCaseExpected="AddonDenial",ClaimsOnly=true,
            Run=wide(session),Session=wide(session),HostProcess=wide("null"),ScenarioSha256=plan_pins.ScenarioSha256},
        workers=data.array({
            {pid=36212,identity=wide("639341386182508673"),hostPid=60412,exit=1,stop="deliberate-interruption"},
            {pid=41744,identity=wide("639341386182508674"),hostPid=60412,exit=0,stop="host-exit"}}),
        workerInterruption=interruption,controls=receipts})
    local state = {data=data,files=files,launcher=launcher,receipt={mode="Full"},plan=document(projected),logs=logs,
        pins={Plan=src.digest("plan"),Launcher=src.digest("launcher"),Receipt=src.digest("result")},
        records={
            Host={identity=wide(host),pid=60412,attempt=1,trace="host.trace.jsonl",stderr="host.stderr.log"},
            A={identity=wide("639341386182508669"),peer=wide(peers.A),trace="client-a.trace.jsonl",log="client-a.log"},
            B={identity=wide("639341386182508671"),peer=wide(peers.B),trace="client-b.trace.jsonl",log="client-b.log"}},
        journal=src.journal(raw,data,launcher.sessionId,wide(host),false)}
    local review = path.join(logs,"review.json")
    data.write(review,{Subject="addon-read-denial",RunId=launcher.runId,FullDisplayRunId="full-display-fixture",
        PlanSha256=state.pins.Plan,LauncherSha256=state.pins.Launcher,ResultSha256=state.pins.Receipt,LogSha256=pins,
        OriginalPlan=original,ReviewRef="fixture-review",HostProcess=wide(host),WorkerLog="worker.log.incarnation-2"})
    return import("session.denial",opt).run({root=ctx.root,cancelled=ctx.cancelled},
        {["review-input"]=review,["review-input-sha256"]=hash.sha256(review)},state,src,dir)
end

local function viewer(ctx, change)
    local _, opt, data, src = modules(ctx)
    local built = timeline(true,change)
    local journal = src.journal(text(built.journal),data,data.decode(session),data.decode(host),true)
    -- Isolate the viewer reader from journal-decoder refusals.
    if change == "viewer-third-contact-count" or change == "viewer-third-contact-body"
        or change == "viewer-third-contact-owner" then
        local commit = assert(journal.commits[begin],"missing fixture third-contact commit")
        assert(commit.snapshot.contacts==3 and commit.snapshot.bodyId==1 and commit.snapshot.owner==2,"wrong fixture third-contact state")
        if change == "viewer-third-contact-count" then
            commit.snapshot.contacts=2
        elseif change == "viewer-third-contact-body" then
            commit.snapshot.bodyId=2
        else
            commit.snapshot.owner=1
        end
    end
    local recipients = {}
    for _,role in ipairs({"A","B"}) do recipients[role] = {Observations=src.client(built.clients[role],data)} end
    -- Join each retained worker word to its own exchange and validation.
    local samples, validated, links = {}, {}, {}
    for _,row in ipairs(src.rows(text(built.workers[2]),data)) do samples[tonumber(row.requestId)] = row end
    for _,row in ipairs(journal.rows) do
        if row.kind=="validatedWorkerReply" and row.incarnation==2 then validated[row.requestId] = row end
    end
    for _,row in ipairs(journal.rows) do
        local sample, reply = samples[row.requestId], validated[row.requestId]
        if row.kind=="worker" and row.incarnation==2 and sample and reply then
            table.insert(links,{hostProcess=data.decode(host),workerProcess=data.decode("639341386182508673"),
                disposition="validated",exchange=row,completion=sample,workerReplyValues={contactAck=sample.contactAck},
                validatedWorkerReply={sourceSequence=reply.sequence,contact=reply.contact}})
        end
    end
    return import("session.viewer_contact",opt).verify({state={journal=journal},src=src,data=data,anchor=anchor,body=1,
        host=data.decode(host),recipients=recipients,roles={
            A={Process=data.decode("639341386182508669"),Peer=data.decode(peers.A),Epoch=1},
            B={Process=data.decode("639341386182508671"),Peer=data.decode(peers.B),Epoch=2,Player=2}}},links)
end

function check(ctx, row, spec, work)
    assert(spec.id==row.id and #spec.refusals>0,"wrong denial reader case")
    local read = spec.reader=="viewer" and function(_, change) return viewer(ctx,change) end
        or function(name, change) return denial(ctx,work,name,change) end
    local result = read("kept")
    if spec.reader=="viewer" then
        assert(result.Begin<result.Ack and result.Ack<result.Cue and result.Cue<result.APublication
            and result.APublication<result.Exit,"viewer edges are out of order")
    else
        assert(spec.reader=="denial" and result.Result=="pass" and result.BeginTick==begin and result.ReplyDeadline==deadline
            and result.RestoredVisibilityTick==visible and #result.ControlReceipts==#controls
            and #result.DeniedReplies==deadline-begin,"complete AddonDenial fixture was not accepted")
        local observed = 0
        for _,entry in ipairs(result.ControlReceipts) do observed = observed+#entry.observations end
        assert(observed==3,"missing original Host refusal observations")
    end
    for i,refusal in ipairs(spec.refusals) do
        local reason
        try {
            function() read("refused-" .. i,refusal.change) end,
            catch {function(err) reason = tostring(err) end}
        }
        assert(reason and reason:find(refusal.reason,1,true),
            "expected refusal [" .. refusal.reason .. "], observed [" .. tostring(reason) .. "]")
    end
    return true
end
