-- Pure projection of launch.lua's public completion/drain predicates.
-- Inputs are snapshots already decoded and identity/sequence/EOF-checked by
-- observations.lua and the existing role collector. This module performs no
-- IO, process operations, access decisions, acceptance or protected release.
-- Worker occurrences alone are not independent per-worker completion proof.
local function empty(value)
    for _ in pairs(value) do return false end
    return true
end

local function result(errors)
    return {schemaVersion=1,ok=#errors==0,errors=errors,evidencePrerequisitesOnly=true,
        acceptance="independent-closed-review-required"}
end

local function positive(v)
    return type(v)=="number" and v>0 and v<=9007199254740991 and v%1==0
end
local function reference(v) return type(v)=="string" and v~="" end

-- Pure join, NOT a process observer. Every process row must be supplied by the
-- independent original process collector; authority/log rows cannot create it.
-- e.host={pid,birthId}; e.processes is a dense array of
-- {pid,birthId,parentPid,parentBirthId,incarnation,startedRef,exitedRef,exitCode,
--  sourceId,startSequence,exitSequence}. Sequences belong to that independent
-- process collector's same original stream, not the authority clock.
-- birthId is the collector's original decimal process-birth token, not a PID,
-- capture label or inferred wall-clock time. Refs identify retained originals.
-- e.starts/e.stops are the original authority PID/incarnation-keyed maps.
-- Deliberate loss uses the separate qualified Full path, not this clean join.
function check_lifetimes(e)
    local errors,workers,seen,births,incarnations={}, {},{},{},{}
    if type(e)~="table" or type(e.host)~="table" or not positive(e.host.pid) or
        not reference(e.host.birthId) or not e.host.birthId:match("^[1-9][0-9]*$") then
        return result({"missing original Host process birth identity"})
    end
    if type(e.processes)~="table" or empty(e.processes) or type(e.starts)~="table" or
        empty(e.starts) or type(e.stops)~="table" then
        return result({"missing independent worker process lifetime evidence"})
    end
    local count=0
    for index,row in pairs(e.processes) do
        count=count+1
        if not positive(index) or type(row)~="table" or not positive(row.pid) or
            not positive(row.incarnation) or not reference(row.birthId) or
            not row.birthId:match("^[1-9][0-9]*$") or row.parentPid~=e.host.pid or
            row.parentBirthId~=e.host.birthId or row.pid==e.host.pid or
            not reference(row.startedRef) or not reference(row.exitedRef) or
            row.startedRef==row.exitedRef or row.exitCode~=0 or
            not reference(row.sourceId) or not positive(row.startSequence) or
            not positive(row.exitSequence) or row.exitSequence<=row.startSequence then
            errors[#errors+1]="missing or inconsistent original worker birth/association/clean exit"
        else
            local key=tostring(row.pid).."/"..tostring(row.incarnation)
            local birth=tostring(row.pid).."/"..row.birthId
            local start,stop=e.starts[key],e.stops[key]
            if seen[key] or births[birth] or incarnations[row.incarnation] then errors[#errors+1]="duplicate original worker lifetime"
            elseif type(start)~="table" or type(stop)~="table" or
                start.kind~="workerReady" or stop.kind~="workerShutdown" or
                start.workerPid~=row.pid or stop.workerPid~=row.pid or
                start.incarnation~=row.incarnation or stop.incarnation~=row.incarnation or
                not positive(start.sequence) or not positive(stop.sequence) or
                stop.sequence<=start.sequence or stop.clean~=true or
                not reference(start.originalRef) or not reference(stop.originalRef) then
                errors[#errors+1]="worker process lifetime lacks matching original ready/shutdown"
            else
                workers[#workers+1]={pid=row.pid,birthId=row.birthId,parentPid=row.parentPid,
                    parentBirthId=row.parentBirthId,incarnation=row.incarnation,exitCode=row.exitCode,
                    startedRef=row.startedRef,exitedRef=row.exitedRef,
                    sourceId=row.sourceId,startSequence=row.startSequence,exitSequence=row.exitSequence,
                    readyRef=start.originalRef,shutdownRef=stop.originalRef}
            end
            seen[key]=true;births[birth]=true;incarnations[row.incarnation]=true
        end
    end
    for index in pairs(e.processes) do
        if not positive(index) or index>count then errors[#errors+1]="worker lifetime array is not dense";break end
    end
    for key in pairs(e.starts) do
        if not seen[key] then errors[#errors+1]="original worker readiness lacks independent lifetime" end
    end
    for key in pairs(e.stops) do
        if not seen[key] then errors[#errors+1]="original worker shutdown lacks independent lifetime" end
    end
    local checked=result(errors);checked.workers=workers
    return checked
end

-- e = {hostPresent=boolean, hostAccounting=closed_roles().Host}
-- Derive hostPresent from the acquired Host record, never missing accounting.
-- This predicate is valid after ordinary OR interrupted/failed collection.
-- A true result means the recorded tree drained, not that collection passed.
-- The caller retains the native worker start/stop join and any separately
-- qualified Full interruption. Cancellation does not prohibit observed drain.
function check_teardown(e)
    local errors={}
    if type(e)~="table" or type(e.hostPresent)~="boolean" then
        return result({"missing explicit Host observation disposition"})
    end
    if not e.hostPresent then return result(errors) end
    local host=e.hostAccounting
    if type(host)~="table" then return result({"missing Host worker-tree accounting"}) end
    if host.accounting_complete~=true then errors[#errors+1]="Host accounting incomplete" end
    if type(host.started)~="number" or host.started<2 or host.started%1~=0 or
        host.started==math.huge then errors[#errors+1]="missing observed Host and worker starts" end
    if type(host.remaining)~="table" or not empty(host.remaining) then
        errors[#errors+1]="Host-owned worker tree has missing or remaining members"
    end
    if host.held~=false then errors[#errors+1]="Host worker-tree hold unresolved" end
    if host.cleanup_failed~=false then errors[#errors+1]="Host worker-tree cleanup unresolved" end
    return result(errors)
end

-- e = {mode, interrupted=boolean, sessionCancelled=boolean,
--      executed, verified, plan, records, finished,
--      closedRoles, workerOccurrences}
-- e.workerEvidence supplies the independent check_lifetimes input. Missing
-- process collection remains missing evidence, never a synthesized worker row.
-- records/finished/closedRoles use the existing role-keyed launch.lua shapes.
-- records' *_end markers must come from successful CLOSED observation reads;
-- a caller must not manufacture them from filenames or an unvalidated footer.
-- This is the common evidence prerequisite only: original mode outcomes,
-- immutable-source checks and input.verify() remain the lead's obligations.
-- Full/RejoinVariant/Protocol retain separate launch.lua completion paths.
-- sessionCancelled is a fresh caller snapshot, not a role terminal flag. The
-- outer final cancellation check remains required before publishing success.
function check_completion(e)
    local errors={}
    if type(e)~="table" then return result({"missing completion evidence"}) end
    if e.interrupted~=false then
        return result({e.interrupted==true and
            "interrupted collection requires the separate qualified completion path" or
            "missing explicit ordinary/interrupted disposition"})
    end
    if e.sessionCancelled~=false then
        errors[#errors+1]=e.sessionCancelled==true and "original session cancelled" or
            "missing explicit session cancellation observation"
    end
    if e.mode~="H11" and e.mode~="EarlyMovement" and e.mode~="OfflineLocal" and e.mode~="LaneLimit" then
        errors[#errors+1]="unsupported original collection mode"
    end
    if e.executed~=true then errors[#errors+1]="original execution missing" end
    if e.verified~=false then errors[#errors+1]="missing initial unverified collection state" end
    if type(e.plan)~="table" then errors[#errors+1]="original selected plan missing" end
    local records=type(e.records)=="table" and e.records or {}
    local finished=type(e.finished)=="table" and e.finished or {}
    local closed=type(e.closedRoles)=="table" and e.closedRoles or {}
    for _,role in ipairs(e.mode=="H11" and {"Host","A"} or {"Host","A","B"}) do
        if type(records[role])~="table" or finished[role]~=true then
            errors[#errors+1]="original selected role incomplete: "..role
        end
    end
    -- Inspect every recorded role, not just the minimum selected set.
    for role,record in pairs(records) do
        local terminal=closed[role]
        if finished[role]~=true or type(terminal)~="table" or terminal.cancelled~=false or
            terminal.timed_out~=false then
            errors[#errors+1]="original recorded role terminal incomplete: "..tostring(role)
        end
        -- stopped() in launch.lua establishes clean exit before finished=true.
        if type(terminal)=="table" and terminal.code~=0 then
            errors[#errors+1]="original normal role exit not observed: "..tostring(role)
        end
        if role~="Host" and (type(record)~="table" or type(record.capture_end)~="table") then
            errors[#errors+1]="original client capture footer missing: "..tostring(role)
        end
    end
    local host=records.Host
    if type(host)~="table" or type(host.authority_end)~="table" then
        errors[#errors+1]="original authority footer missing"
    else
        local footer=host.authority_end
        if footer.complete~=true or footer.stopComplete~=true or footer.droppedRecords~=0 or
            footer.incompleteTicks~=0 then errors[#errors+1]="original authority footer incomplete" end
    end
    for role,record in pairs(records) do
        if role~="Host" and type(record)=="table" and type(record.capture_end)=="table" then
            local footer=record.capture_end
            if footer.droppedRecords~=0 or type(footer.written)~="number" or footer.written<=0 or
                footer.written%1~=0 or footer.written==math.huge or footer.attempted~=footer.written then
                errors[#errors+1]="original client capture footer incomplete: "..tostring(role)
            end
        end
    end
    if type(e.workerOccurrences)~="table" or empty(e.workerOccurrences) then
        errors[#errors+1]="original worker occurrence evidence missing"
    end
    local lifetime=check_lifetimes(e.workerEvidence)
    for _,message in ipairs(lifetime.errors) do errors[#errors+1]=message end
    local lifetimeHost=type(e.workerEvidence)=="table" and e.workerEvidence.host
    if type(host)~="table" or not reference(host.birthId) or type(lifetimeHost)~="table" or
        host.pid~=lifetimeHost.pid or host.birthId~=lifetimeHost.birthId then
        errors[#errors+1]="worker lifetimes not bound to original collected Host birth"
    end
    return result(errors)
end
