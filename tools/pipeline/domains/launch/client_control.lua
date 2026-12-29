-- Private to the Launch supervisor. Only the preselected original test client
-- has a channel. A capture and a fresh request must agree at both ends.
local pcall = import("lib.lua.pcall",{anonymous=true})
local operations = {
    ["live-crash-original"] = {"B",1,"crash"},
    ["live-crash-second"] = {"BClean",2,"crash"},
    ["live-overlap"] = {"B",1,"before-replacement","after-frame","before-cleanup"},
    ["live-candidate"] = {"Incompatible",1,"before-cleanup"},
    ["live-replacement"] = {"BClean",2}
}

local function matches(proof,event,capture,pid,role,attempt,token)
    return type(proof) == "table" and proof.schema == 1 and proof.event == event and
        proof.capture == capture and proof.pid == pid and proof.role == role and
        proof.attempt == attempt and proof.request == token
end

function confirm_crash(row,outer,capture,pid,role,attempt,token)
    local proof = row.simulated_crash
    assert(type(token) == "string" and #token == 32 and token:match("^%x+$") and
           type(capture) == "string" and #capture == 32 and capture:match("^%x+$") and
           type(pid) == "number" and pid > 0 and pid % 1 == 0 and
           matches(proof,"crash",capture,pid,role,attempt,token) and
           ((role == "B" and attempt == 1) or (role == "BClean" and attempt == 2)) and
           proof.code == 0x57534352 and row.pid == pid and row.code == proof.code and outer == 1 and
           row.cancelled == false and row.timed_out == false and row.cleanup_failed == false and
           row.accounting_complete == true and row.held == false and #row.remaining == 0,
           "Missing matching original-handle crash exit")
    return proof
end

local function ticks(value)
    return type(value) == "string" and value:match("^[1-9]%d*$") and
           (#value < 20 or (#value == 20 and value <= "18446744073709551615"))
end

function earlier(left,right)
    return ticks(left) and ticks(right) and (#left < #right or (#left == #right and left < right))
end

function bind(ctx,request,record,data,capture)
    if request.lifecycle == nil then return end
    local step = assert(operations[request.lifecycle],"Unknown client lifecycle")
    local dir,role,attempt = request.dir,step[1],step[2]
    assert(ctx.command == "live-session" and not ctx.slot and not ctx.offline and
           dir == path.join(ctx.work_dir,role) and request.verify and request.deadline and
           request.logs_only and request.allow_failure and request.stream_status and
           not request.observe_tree and not request.control,"Invalid original client lifecycle")
    local index,crash,owner = 3
    local function issue(event,pid,poll,child_exit,current)
        assert(event == step[index] and event and record.role == role and record.attempt == attempt,
               "Unexpected original client observation")
        current()
        local running = data.read(path.join(dir,"running.json"))
        assert(running.schema == 1 and running.capture == capture and running.pid == pid and
               (not owner or owner == pid),"Changed client observation owner")
        owner = pid
        local function complete(result)
            index = index+1
            return result
        end
        local reply = path.join(dir,event .. ".json")
        local function exited()
            if child_exit() or poll(0) then
                current()
                if os.isfile(reply) then return false end
                assert(event == "before-cleanup" and child_exit(),"Original client exited before the observation")
                return true
            end
        end
        if exited() then return complete(false) end
        local token = hash.uuid4():gsub("%-",""):lower()
        local file = path.join(dir,event .. ".request")
        local pending = file .. ".pending"
        for _,name in ipairs({pending,file,reply}) do
            assert(not os.exists(name) and not os.islink(name),"Reused client observation")
        end
        -- The sandbox raises on write failure and returns no success value.
        local stream = assert(io.open(pending,"wb"))
        local written = pcall(function() stream:write(capture .. ":" .. token) end)
        local closed,ok = pcall(function() return stream:close() end)
        assert(written and closed and ok,"Could not publish client request")
        assert(io.readfile(pending,{encoding="binary"}) == capture .. ":" .. token,"Incomplete client request")
        current()
        os.mv(pending,file)
        assert(os.isfile(file) and not os.islink(file) and not os.exists(pending),"Missing client request")
        if event == "crash" then
            crash = token
            record.crash_request = token
            return complete(true)
        end
        while not os.isfile(reply) do
            current()
            if exited() then return complete(false) end
            poll(10)
        end
        current()
        local proof = data.read(reply)
        assert(matches(proof,event,capture,pid,role,attempt,token) and proof.exited == false,
               "Missing original live client observation")
        record.observations = record.observations or {}
        record.observations[event] = proof
        return complete(true)
    end
    local function terminal(row,outer)
        local life = row.lifetime
        assert(index == #step+1 and row.accounting_complete == true and
               (not owner or row.pid == owner) and type(life) == "table" and life.schema == 1 and
               life.capture == capture and life.pid == row.pid and life.role == role and life.attempt == attempt and
               earlier(life.created,life.exited),"Missing original client lifecycle or times")
        if crash then
            assert(not os.exists(path.join(dir,"cancel")),"Cancelled crash")
            confirm_crash(row,outer,capture,owner,role,attempt,crash)
        else
            assert(row.simulated_crash == nil,"Unrequested client crash observation")
        end
        record.lifetime = life
    end
    return {request=issue,terminal=terminal}
end
