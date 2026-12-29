local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
-- Match public worker completions to the Host transport, validation and lane.
local function integer(v, min, max)
    return type(v) == "number" and v%1 == 0 and v >= min and v <= max
end

local function one(rows, name, value)
    local found
    for _,row in ipairs(rows) do
        if row[name] == value then
            assert(not found, "Ambiguous worker " .. name)
            found = row
        end
    end
    assert(found, "Missing worker " .. name)
    return found
end

local function key(row)
    return identity.decimal(row.incarnation) .. "/" .. identity.decimal(row.requestId)
end

local function unique(index, id, row)
    assert(not index[id], "Repeated worker lifecycle or exchange " .. id)
    index[id] = row
end

local function positive(s, row, fields)
    for field in fields:gmatch("%S+") do
        assert(s.src.positive(row[field]), "Invalid worker " .. field)
    end
end

function index(s)
    s.exchanges, s.validated, s.events = {}, {}, {}
    s.ready, s.lost, s.shutdown = {}, {}, {}
    local lifecycle = {workerReady=s.ready,workerLost=s.lost,workerShutdown=s.shutdown}
    for _,row in ipairs(s.journal.rows) do
        if row.kind == "worker" then
            positive(s,row,"incarnation requestId requestTick tick")
            unique(s.exchanges,key(row),row)
            table.insert(s.events,row)
        elseif row.kind == "validatedWorkerReply" then
            positive(s,row,"incarnation requestId tick")
            unique(s.validated,key(row),row)
            assert(s.absent(row.contact) or row.contact.beginTick ~= s.beginTick, "Denied contact was acknowledged")
        elseif lifecycle[row.kind] then
            positive(s,row,"incarnation")
            unique(lifecycle[row.kind],row.incarnation,row)
        elseif row.kind == "workerQualification" then
            assert(not s.qualification, "Repeated worker interruption qualification")
            s.qualification = row
        end
    end
end

local function stream(s,name,may_be_prefix)
    local records = s.src.rows(s.read(name),s.data)
    local last = records[#records]
    positive(s,last,"pid incarnation")
    local closed = last.kind == "worker_footer"
    if closed then
        assert(last.schemaVersion == 1 and last.complete == true and #records >= 2
            and last.attemptedRecords == #records-1 and last.writtenRecords == last.attemptedRecords
            and last.droppedRecords == 0, "Incomplete AddonDenial worker stream")
        table.remove(records)
    else assert(may_be_prefix, "Replacement worker lacks a complete footer") end
    local by_request = {}
    for i,row in ipairs(records) do
        assert(row.kind == "worker_completion" and row.schemaVersion == 1 and row.sequence == i
            and row.pid == last.pid and row.incarnation == last.incarnation and s.src.positive(row.requestTick)
            and type(row.requestId) == "string" and #row.requestId <= 128 and row.requestId:match("^[1-9]%d*$"),
            "Foreign or unordered worker completion")
        unique(by_request,row.requestId,row)
    end
    return {pid=last.pid,incarnation=last.incarnation,closed=closed,rows=records,by_request=by_request}
end

local function returned(event, sample)
    return event.outcome == "reply" and sample.outcome == "reply" and event.returnedRequestId == event.requestId
        and identity.decimal(event.requestId) == sample.requestId and event.returnedIncarnation == sample.incarnation
end

local function committed(event, sample, lane)
    return returned(event,sample) and lane and lane.requestId == event.requestId and type(lane.beforeXMm) == "number"
        and type(lane.afterXMm) == "number" and lane.beforeXMm ~= lane.afterXMm
end

local function prefix(s, worker, ready, loss, cutoff)
    local faults = {module=true,trap=true,fuel=true,deadline=true,refused=true,internal=true}
    for _,row in ipairs(worker.rows) do
        local e = s.exchanges[identity.decimal(row.incarnation) .. "/" .. row.requestId]
        assert(e and e.workerPid == worker.pid and e.requestTick == row.requestTick and e.tick < cutoff
            and e.sequence > ready.sequence and e.sequence < loss.sequence, "Invalid interrupted worker prefix")
        local lane = s.journal.commits[e.tick]
        if not committed(e,row,lane) then
            assert((returned(e,row) or (faults[row.outcome] and e.outcome == "fault")) and lane
                and type(lane.beforeXMm) == "number" and lane.beforeXMm == lane.afterXMm,
                "Unproved pre-interruption lane effect")
        end
    end
    for _,e in ipairs(s.events) do
        if e.incarnation == worker.incarnation and e.sequence > ready.sequence and e.tick < cutoff
            and (e.outcome == "reply" or e.outcome == "fault") then
            assert(worker.by_request[identity.decimal(e.requestId)], "Missing completion from interrupted prefix")
        end
    end
end

local function recovery(s, worker, observed, loss)
    local inc = observed.replacementIncarnation
    local child = one(s.launcher.workers,"identity",observed.replacementProcess)
    local ready, stop = s.ready[inc], s.shutdown[inc]
    local e = s.journal.rows[observed.recoveredExchangeSequence]
    assert(inc > worker.incarnation and child.pid ~= worker.pid and child.hostPid == s.host.pid and child.exit == 0
        and ready and ready.workerPid == child.pid and ready.sequence == observed.replacementSequence
        and ready.sequence > loss.sequence and stop and stop.workerPid == child.pid and stop.clean == true
        and stop.sequence == observed.replacementShutdownSequence and e and e.kind == "worker"
        and e.incarnation == inc and e.workerPid == child.pid and e.sequence > ready.sequence and e.sequence < stop.sequence
        and e.tick > s.ticks["worker-interrupted"] and e.tick <= s.ticks["fresh-worker-control"],
        "Worker replacement lifecycle differs")
    local fresh = stream(s,"worker.log.incarnation-" .. inc,false)
    local sample = fresh.by_request[identity.decimal(e.requestId)]
    assert(fresh.pid == child.pid and fresh.incarnation == inc and sample and sample.requestTick == e.requestTick
        and committed(e,sample,s.journal.commits[e.tick]), "Missing committed replacement-worker recovery")
end

local function interrupted(s, worker, child, ready)
    local o, q = s.launcher.workerInterruption, s.qualification
    assert(s.data.is_object(o) and q, "Missing interrupted worker and qualification")
    positive(s,o,"controlTick process pid requestId requestTick incarnation qualificationSequence exchangeSequence " ..
        "lostSequence replacementSequence replacementIncarnation replacementProcess replacementShutdownSequence recoveredExchangeSequence")
    positive(s,q,"tick requestId workerPid requestedIncarnation incarnation")
    local loss = s.lost[worker.incarnation]
    local arm, restore = s.controls["worker-interrupted"], s.controls["fresh-worker-control"]
    local function exit_matches(code) return s.absent(code) or code == child.exit end
    assert(child.stop == "deliberate-interruption" and integer(child.exit,-2147483648,2147483647) and child.exit ~= 0
        and o.hostProcess == s.host.identity and o.authorityLog == s.journalName and o.process == child.identity
        and o.pid == worker.pid and o.incarnation == worker.incarnation and arm.tick == o.controlTick
        and arm.evidenceId == o.evidenceId and arm.workerIncarnation == o.incarnation
        and restore.workerIncarnation == o.replacementIncarnation, "Interruption process or receipt differs")
    assert(q.sequence == o.qualificationSequence and q.sequence > ready.sequence and q.outcome == "exited"
        and s.absent(q.refusal) and s.absent(q.failure) and s.absent(q.osErrorKind) and exit_matches(q.exitCode)
        and q.workerPid == o.pid and q.incarnation == o.incarnation and q.requestedIncarnation == q.incarnation
        and q.requestId == o.requestId and q.tick == o.requestTick and q.tick >= o.controlTick
        and not s.shutdown[o.incarnation] and loss and loss.sequence == o.lostSequence and loss.sequence > ready.sequence
        and loss.workerPid == o.pid and loss.failure.kind == "exited" and exit_matches(loss.failure.exitCode),
        "Missing observed worker exit qualification or loss")
    local e = s.exchanges[key(o)]
    local lane = s.journal.commits[q.tick]
    assert(e and (e.outcome == "expired" or e.outcome == "unavailable" or
            (e.outcome == "fault" and e.failure.kind == "exited" and exit_matches(e.failure.exitCode)))
        and e.sequence == o.exchangeSequence and e.sequence > ready.sequence and e.workerPid == worker.pid
        and e.requestTick == q.tick and e.tick == q.tick and e.tick > s.visibleTick
        and e.tick <= s.ticks["worker-interrupted"] and s.absent(e.returnedRequestId) and s.absent(e.returnedIncarnation)
        and not s.validated[key(e)] and lane and type(lane.beforeXMm) == "number" and lane.beforeXMm == lane.afterXMm,
        "Interrupted exchange returned a reply, changed the lane or lacks its original observation")
    prefix(s,worker,ready,loss,q.tick)
    recovery(s,worker,o,loss)
end

local function reply(s,worker,event)
    local sample = worker.by_request[identity.decimal(event.requestId)]
    local validated = s.validated[key(event)]
    assert(sample and validated and event.workerPid == worker.pid and event.incarnation == worker.incarnation
        and returned(event,sample) and sample.requestTick == event.requestTick and validated.tick == event.tick
        and validated.sequence > event.sequence, "Original worker request and validated reply differ")
    assert(integer(sample.direction,-1,1) and integer(sample.steps,0,4294967295) and integer(sample.hits,0,4294967295)
        and integer(sample.requestXmm,-2147483648,2147483647) and integer(sample.requestContact,0,1)
        and type(validated.contactAck) == "boolean" and sample.contactAck == (validated.contactAck and 1 or 0)
        and sample.direction == validated.direction and validated.contact ~= nil, "Worker reply operands differ")
    if not s.absent(validated.contact) then
        local contact = validated.contact
        positive(s,contact,"bodyId beginTick cueId")
        assert(validated.contactAck and contact.beginTick < validated.tick, "Invalid acknowledgement lineage")
        for k in pairs(contact) do assert(k == "bodyId" or k == "beginTick" or k == "cueId") end
    end
    return sample,validated
end

function verify(s)
    local name = s.review.WorkerLog
    local worker = stream(s,name,true)
    local child = one(s.launcher.workers,"pid",worker.pid)
    local ready = s.ready[worker.incarnation]
    assert(child.hostPid == s.host.pid and ready and ready.workerPid == worker.pid
        and (name == "worker.log" or name == "worker.log.incarnation-" .. worker.incarnation),
        "Foreign AddonDenial worker stream")
    if worker.closed then
        assert(child.exit == 0, "Clean worker footer lacks ordinary exit")
    else
        interrupted(s,worker,child,ready)
    end
    local denied = s.data.array()
    for _,event in ipairs(s.events) do
        if event.sequence > s.beginSequence and event.requestTick >= s.beginTick and event.requestTick <= s.deadline then
            local sample, validation = reply(s,worker,event)
            assert(event.sequence > ready.sequence and event.tick <= s.deadline and sample.requestContact == 0
                and not validation.contactAck and s.absent(validation.contact),
                "Denied contact reached the addon or was acknowledged")
            table.insert(denied,{HostExchangeSequence=event.sequence,WorkerSequence=sample.sequence,
                                ValidationSequence=validation.sequence})
        end
    end
    assert(#denied > 0,"Missing original denied contact exchange")
    for _,offset in ipairs({1280,1440}) do
        local tick = s.anchor+offset
        local event = one(s.events,"requestTick",tick)
        local sample = reply(s,worker,event)
        local original = s.journal.commits[tick-1].snapshot.positionMm[1]
        assert(event.sequence > ready.sequence and integer(original,-2147483648,2147483647) and original ~= 0
            and sample.requestXmm == (offset == 1280 and 0 or original), "Missing actual masked or restored guest position")
    end
    return denied
end
