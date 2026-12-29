-- Publish references to a qualified Full interruption only after the original
-- Host and workers have closed. Qualification belongs to the session provider.
local opts = {rootdir=path.join(os.scriptdir(),"../gameplay/session"),anonymous=true}
local src = import("sources",opts)
local identity = import("identity",opts)
local null = import("core.base.json",{anonymous=true}).purenull

local function absent(value) return value == nil or value == null end

local function one(rows,label,match)
    local found
    for _,row in ipairs(rows) do
        if match(row) then
            assert(not found,"Ambiguous original " .. label)
            found = row
        end
    end
    return assert(found,"Missing original " .. label)
end

local function control(joined,host,plan,name,scope,worker)
    local action = one(joined.controls,name,function(r) return r.name == name end)
    local phase = one(joined.phases,name .. " checkpoint",function(r) return r.signal == name end)
    local planned = plan.Signals[name]
    assert(action.scope == scope and action.role == "Host" and action.process == host.identity and
        action.attempt == host.attempt and action.serverPid == host.pid and action.workerIncarnation == worker.incarnation and
        type(action.receiptPath) == "string" and src.pin(action.receiptSha256) and
        action.evidenceId == action.receiptPath .. "@" .. action.receiptSha256 and
        src.positive(action.notBeforeTick) and action.notBeforeTick <= action.tick and action.tick < action.beforeTick and
        phase.role == "Host" and phase.process == host.identity and phase.attempt == host.attempt and
        phase.tick == planned.Tick and action.beforeTick <= phase.tick,"Unbound original " .. name)
    return action,phase.tick
end

local function read_log(root,joined,leaf)
    local pin = assert(joined.logSha256[leaf],"Missing original log pin")
    local raw = src.read(src.basename(path.join(root,"logs"),leaf),pin,false,67108864)
    assert(raw:sub(-1) == "\n","Partial original observation")
    return (raw:gsub("^\239\187\191",""))
end

-- A contiguous prefix can still be missing whole final records. The original
-- Host journal supplies the expected completions before the qualified loss.
local function expected_prefix(rows,worker,ready,loss,qualification)
    local expected = {}
    for _,row in ipairs(rows) do
        if row.kind == "worker" and row.incarnation == worker.incarnation and
           row.sequence > ready.sequence and row.sequence < loss.sequence and
           row.tick < qualification.tick and (row.outcome == "reply" or row.outcome == "fault") then
            local key = identity.decimal(row.requestId)
            assert(row.workerPid == worker.pid and not expected[key],"Ambiguous original worker prefix")
            expected[key] = row
        end
    end
    return expected
end

local faults = {module=true,trap=true,fuel=true,deadline=true,refused=true,internal=true}

-- The replacement's matching reply must precede its genuine clean footer.
local function completion(root,joined,data,worker,event,prefix)
    local leaf = worker.incarnation == 1 and "worker.log" or "worker.log.incarnation-" .. identity.decimal(worker.incarnation)
    local rows = src.rows(read_log(root,joined,leaf),data)
    local request,matched = identity.decimal(event.requestId),nil
    if not prefix then
        local footer = table.remove(rows)
        assert(footer.kind == "worker_footer" and footer.schemaVersion == 1 and footer.pid == worker.pid and
            footer.incarnation == worker.incarnation and footer.complete == true and footer.droppedRecords == 0 and
            footer.attemptedRecords == #rows and footer.writtenRecords == #rows,"Incomplete replacement worker terminal")
    end
    for i,row in ipairs(rows) do
        assert(row.kind == "worker_completion" and row.schemaVersion == 1 and row.sequence == i and
            row.pid == worker.pid and row.incarnation == worker.incarnation and type(row.requestId) == "string" and
            src.positive(row.requestTick),"Different or incomplete original worker stream")
        if prefix then
            local original = prefix[row.requestId]
            assert(original and row.requestId ~= request and row.requestTick == original.requestTick and
                row.requestTick < event.requestTick and
                ((original.outcome == "reply" and row.outcome == "reply" and
                    not absent(original.returnedRequestId) and identity.decimal(original.returnedRequestId) == row.requestId and
                    original.returnedIncarnation == worker.incarnation) or
                 (original.outcome == "fault" and faults[row.outcome])),
                "Worker prefix differs from original Host completion")
            prefix[row.requestId] = nil
        elseif row.requestId == request then
            assert(not matched and row.requestTick == event.requestTick and row.outcome == "reply",
                "Conflicting worker completion at interruption or recovery")
            matched = row
        end
    end
    assert(#rows > 0 and (matched or (prefix and next(prefix) == nil)),"Missing worker prefix or replacement reply")
end

function publish(root,joined,host,retained,plan,data)
    local qualified = retained.qualifiedWorkerLifetimes
    assert(joined.mode == "Full" and data.is_array(qualified) and #qualified == 1 and
        host.authority == host.trace .. ".authority.jsonl","Missing unique qualified Full interruption")
    local original = qualified[1]
    local old = one(joined.workers,"interrupted worker",function(w) return w.stop == "deliberate-interruption" end)
    local new = joined.workers[#joined.workers]
    assert(original.pid == old.pid and original.birthId == old.birthId and original.incarnation == old.incarnation and
        original.exitCode == old.exit and old.exit ~= 0 and original.sha256 == old.lifetime.sha256 and
        original.qualificationRef:match("%S") and original.lostRef:match("%S") and original.qualificationRef ~= original.lostRef and
        old.hostPid == host.pid and new.hostPid == host.pid and old.identity ~= new.identity and old.pid ~= new.pid and
        old.exitedAt <= new.startedAt and old.incarnation < new.incarnation and new.stop == "Clean" and new.exit == 0,
        "Qualified interruption differs from original worker lifetimes")
    local arm,cutoff = control(joined,host,plan,"worker-interrupted","armedOwnedWorkerLoss",old)
    local restore,finish = control(joined,host,plan,"fresh-worker-control","recoveryReady",new)
    local journal = src.journal(read_log(root,joined,host.authority),data,joined.sessionId,host.identity,plan.FullDisplay ~= nil)
    local rows = journal.rows
    local function lifecycle(kind,worker)
        local row = one(rows,kind,function(r) return r.kind == kind and r.incarnation == worker.incarnation end)
        assert(row.workerPid == worker.pid,"Worker lifecycle PID differs")
        return row
    end
    local start,loss = lifecycle("workerReady",old),lifecycle("workerLost",old)
    local ready,stop = lifecycle("workerReady",new),lifecycle("workerShutdown",new)
    local q = one(rows,"worker qualification",function(r) return r.kind == "workerQualification" end)
    local function exit_matches(code) return absent(code) or code == old.exit end
    assert(q.outcome == "exited" and absent(q.failure) and absent(q.refusal) and absent(q.osErrorKind) and
        exit_matches(q.exitCode) and q.workerPid == old.pid and q.requestedIncarnation == old.incarnation and
        q.incarnation == old.incarnation and src.positive(q.requestId) and arm.tick <= q.tick and q.tick <= cutoff and
        loss.failure.kind == "exited" and exit_matches(loss.failure.exitCode) and start.sequence < q.sequence and
        start.sequence < loss.sequence and loss.sequence < ready.sequence and stop.clean == true and
        rows[#rows].workerShutdown == true and rows[#rows].tick >= finish,"Unconfirmed original loss or recovery")
    local failed = one(rows,"interrupted exchange",function(r)
        return r.kind == "worker" and r.incarnation == old.incarnation and r.requestId == q.requestId
    end)
    local idle = journal.commits[q.tick]
    assert(failed.workerPid == old.pid and failed.tick == q.tick and failed.requestTick == q.tick and
        failed.sequence > start.sequence and absent(failed.returnedRequestId) and absent(failed.returnedIncarnation) and
        (failed.outcome == "expired" or failed.outcome == "unavailable" or
            (failed.outcome == "fault" and failed.failure.kind == "exited" and exit_matches(failed.failure.exitCode))) and
        idle and idle.sequence > failed.sequence and idle.requestId == null and idle.committedDirection == null and
        type(idle.beforeXMm) == "number" and idle.beforeXMm == idle.afterXMm,
        "Interrupted worker returned a reply or committed motion")
    local fresh = one(rows,"committed replacement exchange",function(r)
        if r.kind ~= "worker" or r.incarnation ~= new.incarnation or r.tick <= cutoff or r.tick > finish then return false end
        local commit = journal.commits[r.tick]
        return commit and commit.requestId == r.requestId and commit.beforeXMm ~= commit.afterXMm
    end)
    local motion = journal.commits[fresh.tick]
    assert(fresh.workerPid == new.pid and fresh.outcome == "reply" and fresh.returnedRequestId == fresh.requestId and
        fresh.returnedIncarnation == new.incarnation and src.positive(fresh.requestId) and src.positive(fresh.requestTick) and
        fresh.tick >= restore.tick and ready.sequence < fresh.sequence and fresh.sequence < motion.sequence and
        motion.sequence < stop.sequence and type(motion.beforeXMm) == "number" and type(motion.afterXMm) == "number" and
        (motion.committedDirection == 1 or motion.committedDirection == -1) and
        (motion.afterXMm-motion.beforeXMm)*motion.committedDirection > 0,
        "Missing original committed replacement reply")
    for _,r in ipairs(rows) do
        assert(not (r.kind == "workerShutdown" and r.incarnation == old.incarnation) and
            not (r.kind == "workerLost" and r.incarnation == new.incarnation) and
            not (r.kind == "worker" and r ~= fresh and r.incarnation == new.incarnation and r.requestId == fresh.requestId) and
            not (r.kind == "validatedWorkerReply" and r.incarnation == old.incarnation and r.requestId == q.requestId),
            "Conflicting worker disposition")
    end
    completion(root,joined,data,old,failed,expected_prefix(rows,old,start,loss,q))
    completion(root,joined,data,new,fresh)
    return {hostProcess=host.identity,authorityLog=host.authority,controlTick=arm.tick,evidenceId=arm.evidenceId,
        process=old.identity,pid=old.pid,incarnation=old.incarnation,requestId=q.requestId,requestTick=q.tick,
        qualificationSequence=q.sequence,exchangeSequence=failed.sequence,lostSequence=loss.sequence,
        interruptedCommitSequence=idle.sequence,replacementSequence=ready.sequence,replacementProcess=new.identity,
        replacementIncarnation=new.incarnation,replacementShutdownSequence=stop.sequence,
        recoveredExchangeSequence=fresh.sequence,recoveredRequestId=fresh.requestId,recoveredRequestTick=fresh.requestTick,
        recoveredCommitSequence=motion.sequence,qualificationRef=original.qualificationRef,lostRef=original.lostRef}
end
