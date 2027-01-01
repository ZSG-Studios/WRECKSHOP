-- Synthetic closed evidence exercising the production Full interruption publisher.
function check(ctx, work)
    local opts = {rootdir=ctx.root, anonymous=true}
    local data = import("tools.pipeline.core.data", opts)
    local interruption = import("tools.pipeline.domains.launch.worker_interruption", opts)
    local json = import("core.base.json", {anonymous=true})
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local authority, interrupted, replacement = "host.jsonl.authority.jsonl", "worker.log", "worker.log.incarnation-2"
    local lifetime = {sha256=string.rep("A", 64)}
    local host = {identity=10, pid=100, attempt=1, trace="host.jsonl", authority=authority}
    local old = {identity=20, pid=200, hostPid=100, birthId="2000", incarnation=1,
                 stop="deliberate-interruption", exit=1, exitedAt=20, lifetime=lifetime}
    local new = {identity=30, pid=300, hostPid=100, incarnation=2, stop="Clean", exit=0, startedAt=21}
    local qualification = {pid=200, birthId="2000", incarnation=1, exitCode=1, sha256=lifetime.sha256,
                           qualificationRef="authority#3", lostRef="authority#4"}
    local retained = {qualifiedWorkerLifetimes={qualification}}
    local joined = {mode="Full", sessionId=1, workers={old,new}, controls={}, phases={}, logSha256={}}
    local plan = {Signals={}}
    local function control(name, scope, worker, tick, cutoff)
        joined.controls[#joined.controls+1] = {name=name, scope=scope, role="Host", process=10, attempt=1,
            serverPid=100, workerIncarnation=worker.incarnation, receiptPath=name..".json",
            receiptSha256=lifetime.sha256, evidenceId=name..".json@"..lifetime.sha256,
            notBeforeTick=tick, tick=tick, beforeTick=cutoff}
        joined.phases[#joined.phases+1] = {signal=name, role="Host", process=10, attempt=1, tick=cutoff}
        plan.Signals[name] = {Tick=cutoff}
    end
    control("worker-interrupted", "armedOwnedWorkerLoss", old, 1770, 1774)
    control("fresh-worker-control", "recoveryReady", new, 1800, 1854)

    local function record(row)
        return json.encode(row, {pure=true}) .. "\n"
    end
    local function write(leaf, bytes)
        local file = path.join(work, "logs", leaf)
        io.writefile(file, bytes, {encoding="binary"})
        joined.logSha256[leaf] = hash.sha256(file):upper()
    end
    local rows = {
        {kind="workerReady", incarnation=1, workerPid=200},
        {kind="worker", incarnation=1, workerPid=200, tick=1769, requestTick=1769, requestId=11,
         outcome="reply", returnedRequestId=11, returnedIncarnation=1},
        {kind="workerQualification", incarnation=1, requestedIncarnation=1, workerPid=200, tick=1773,
         requestId=12, outcome="exited", exitCode=1},
        {kind="workerLost", incarnation=1, workerPid=200, failure={kind="exited", exitCode=1}},
        {kind="worker", incarnation=1, workerPid=200, tick=1773, requestTick=1773, requestId=12, outcome="expired"},
        {kind="laneCommit", tick=1773, snapshotStatus="observed", requestId=json.purenull,
         committedDirection=json.purenull, beforeXMm=0, afterXMm=0},
        {kind="workerReady", incarnation=2, workerPid=300},
        {kind="worker", incarnation=2, workerPid=300, tick=1801, requestTick=1801, requestId=13,
         outcome="reply", returnedRequestId=13, returnedIncarnation=2},
        {kind="laneCommit", tick=1801, snapshotStatus="observed", requestId=13,
         committedDirection=1, beforeXMm=0, afterXMm=10},
        {kind="workerShutdown", incarnation=2, workerPid=300, clean=true},
        {kind="hostStop", tick=1854, appExitCode=0, workerShutdown=true},
    }
    local function journal()
        local lines = {record({kind="authorityCapture", schemaVersion=1, runId=1, sessionId=1, process=10})}
        for i,row in ipairs(rows) do
            row.sequence = i
            lines[#lines+1] = record(row)
        end
        lines[#lines+1] = record({kind="end", complete=true, stopComplete=true, lastTick=1854,
            attempted=#rows, written=#rows, incompleteTicks=0, workerTelemetryDrops=0, droppedRecords=0})
        return table.concat(lines)
    end
    local function completion(worker, request, tick, sequence)
        return record({kind="worker_completion", schemaVersion=1, pid=worker.pid, incarnation=worker.incarnation,
                       sequence=sequence, requestId=request, requestTick=tick, outcome="reply"})
    end
    local function finish(drops)
        return record({kind="worker_footer", schemaVersion=1, pid=300, incarnation=2,
            attemptedRecords=1+drops, writtenRecords=1, droppedRecords=drops, complete=drops==0})
    end
    local prefix = completion(old, "11", 1769, 1)
    local fresh = completion(new, "13", 1801, 1)
    local function publish()
        return interruption.publish(work, joined, host, retained, plan, data)
    end
    local function refuses(reason)
        local ok, failure = pcall(publish)
        assert(not ok and tostring(failure):find(reason,1,true),
               "Expected refusal '" .. reason .. "', got " .. tostring(failure))
    end

    os.mkdir(path.join(work,"logs"))
    write(authority, journal())
    write(interrupted, prefix)
    write(replacement, fresh .. finish(0))
    local proof = publish()
    assert(proof.hostProcess==10 and proof.pid==200 and proof.incarnation==1 and proof.requestId==12
           and proof.interruptedCommitSequence==6 and proof.replacementProcess==30
           and proof.replacementIncarnation==2 and proof.recoveredRequestId==13
           and proof.recoveredCommitSequence==9 and proof.replacementShutdownSequence==10)

    write(interrupted, prefix .. '{"kind":"worker_completion"')
    refuses("Partial original observation")
    table.insert(rows, 3, {kind="worker", incarnation=1, workerPid=200, tick=1770, requestTick=1770,
        requestId=14, outcome="reply", returnedRequestId=14, returnedIncarnation=1})
    write(authority, journal())
    write(interrupted, prefix)
    refuses("Missing worker prefix or replacement reply")
    write(interrupted, prefix .. completion(old, "14", 1770, 2))
    assert(publish().requestId==12)
    table.remove(rows,3)
    write(authority, journal())
    write(interrupted, completion(new, "11", 1769, 1))
    refuses("Different or incomplete original worker stream")
    write(interrupted, prefix)
    old.exit = 0
    refuses("Qualified interruption differs from original worker lifetimes")
    old.exit = 1
    write(replacement, fresh .. finish(1))
    refuses("Incomplete replacement worker terminal")
    write(replacement, fresh .. finish(0))
    assert(publish().recoveredRequestId==13)
    return true
end
