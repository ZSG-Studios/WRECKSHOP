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
    return result(errors)
end
