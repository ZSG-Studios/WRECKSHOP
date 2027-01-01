local pcall = import("lib.lua.pcall",{anonymous=true})

-- A PID alone may be reused. Each child also owns a fresh capture identity.
local function natural(n)
    return type(n) == "number" and n >= 0 and n % 1 == 0 and n <= 9007199254740991
end

function tracker(data,capture)
    local last
    return function(row,pid,elapsed,final,diagnostic,recheck)
        if diagnostic then diagnostic.category = "active-receipt" end
        assert(data.is_object(row) and row.schema == 1 and row.capture == capture and
               natural(pid) and pid > 0 and row.pid == pid and row.final == final and
               natural(row.sequence) and row.sequence > 0 and natural(row.elapsed_ms) and
               data.is_array(row.streams) and #row.streams == 2, "Invalid stream observation")

        if last then
            assert(not last.final and pid == last.pid and row.sequence >= last.sequence and
                   row.elapsed_ms >= last.elapsed_ms, "Regressed stream observation")
            if row.sequence == last.sequence then
                assert(not final and row.elapsed_ms == last.elapsed_ms, "Reused stream sequence")
            end
        end
        for index,name in ipairs({"stdout","stderr"}) do
            local item = row.streams[index]
            assert(data.is_object(item) and item.name == name and natural(item.bytes) and
                   (item.state == "open" or item.state == "flushing" or item.state == "closed" or item.state == "faulted"),
                   "Invalid stream identity or state")
            if last then
                local before = last.streams[index]
                assert(item.bytes >= before.bytes, "Regressed stream bytes")
                if row.sequence == last.sequence or before.state == "closed" or before.state == "faulted" then
                    assert(item.bytes == before.bytes and item.state == before.state, "Changed closed or reused stream observation")
                elseif before.state == "flushing" then
                    assert(item.bytes == before.bytes and item.state ~= "open","Stream reopened after EOF")
                end
            end
            if final then assert(item.state == "closed","Child logs did not drain") end
        end
        -- Live observations refresh every 200 ms. Include supervisor startup
        -- and scheduling in the allowed lag. The native final capture
        -- precedes the terminal reading on the same clock.
        if diagnostic then diagnostic.category = "active-clock" end
        if not final and recheck then elapsed = recheck(row.elapsed_ms,elapsed,diagnostic) end
        local upper = final and elapsed or elapsed + 1
        assert(row.elapsed_ms <= upper and (final or elapsed - row.elapsed_ms <= 3000),
               "Stale stream observation")
        last = row
        return row.streams
    end
end

local function reading(diagnostic,key,value)
    if type(value) == "number" and natural(math.abs(value)) then diagnostic[key] = value end
end

function monitor(data,capture,dir,start,timing)
    local inspect = tracker(data,capture)
    local clock = timing and timing.clock or os.mclock
    local function pause(ms)
        coroutine.wrap(function() os.sleep(ms) end)()
    end
    local function recheck(observed,elapsed,diagnostic,deadline)
        local gap = observed - elapsed - 1
        -- The Windows GetTickCount sample can lag the native Instant sample.
        -- Observe once more within one tick of disagreement, then check the
        -- original bound against the real second reading.
        if timing and timing.host == "windows" and elapsed >= 0 and gap > 0 and gap <= 16 and
           (not deadline or start + elapsed + 16 < deadline) then
            local wait = timing.pause or pause
            wait(16)
            elapsed = clock() - start
            reading(diagnostic,"parentRecheckElapsedMs",elapsed)
            assert(not deadline or start + elapsed < deadline,"Stream observation deadline expired")
        end
        return elapsed
    end
    local read = timing and timing.read or io.readfile
    local function acquire(file,diagnostic)
        diagnostic.category = "active-snapshot-file"
        assert(os.isfile(file) and not os.islink(file),"Expected ordinary active stream snapshot")
        diagnostic.category = "active-snapshot-read"
        diagnostic.snapshotReadAttempts = (diagnostic.snapshotReadAttempts or 0) + 1
        local ok, raw = pcall(read,file,{encoding="binary"})
        if ok and type(raw) == "string" then return raw end
    end
    local function observe(pid,diagnostic)
        diagnostic = diagnostic or {}
        diagnostic.snapshotReadAttempts = 0
        local file = path.join(dir,"streams.json")
        local raw = acquire(file,diagnostic)
        local deadline = timing and timing.deadline
        -- Windows can refuse an open while the publisher replaces the leaf.
        -- The sandbox reader exposes no structured error code. Allow one
        -- reacquisition of the ordinary leaf, only with one clock tick of
        -- deadline headroom. The successful byte string is decoded once.
        if raw == nil and timing and timing.host == "windows" and deadline and clock() + 16 < deadline then
            local wait = timing.pause or pause
            wait(2)
            assert(clock() < deadline,"Stream snapshot read deadline expired")
            raw = acquire(file,diagnostic)
            assert(clock() < deadline,"Stream snapshot read deadline expired")
        end
        assert(raw ~= nil,"Active stream snapshot unavailable")
        diagnostic.category = "active-snapshot-json"
        local row = data.decode(raw,file)
        local elapsed = clock() - start
        reading(diagnostic,"parentElapsedMs",elapsed)
        if type(row) == "table" then
            reading(diagnostic,"captureElapsedMs",row.elapsed_ms)
            reading(diagnostic,"sequence",row.sequence)
        end
        local streams = inspect(row,pid,elapsed,false,diagnostic,function(observed,first,detail)
            detail.category = "active-log-extent"
            for _,item in ipairs(row.streams) do
                local log = path.join(dir,item.name .. ".log")
                assert(not os.islink(log) and os.isfile(log) and os.filesize(log) >= item.bytes,
                       "Active capture lost its log or observed bytes")
            end
            detail.category = "active-clock"
            return recheck(observed,first,detail,timing and timing.deadline)
        end)
        local pumps = {}
        for i,item in ipairs(streams) do
            local cancelled = os.exists(path.join(dir,"cancel")) == true
            diagnostic[item.name .. "State"] = item.state
            diagnostic.cancelMarker = diagnostic.cancelMarker or cancelled
            pumps[i] = {IsFaulted=item.state == "faulted", IsCanceled=cancelled,
                        IsCompleted=item.state == "closed" or item.state == "flushing"}
        end
        diagnostic.category = "active-stream-state"
        return pumps
    end
    local function drain(row,diagnostic)
        diagnostic = diagnostic or {}
        diagnostic.category = "terminal-clock"
        reading(diagnostic,"terminalElapsedMs",row.elapsed_ms)
        if type(row.capture_status) == "table" then
            reading(diagnostic,"captureElapsedMs",row.capture_status.elapsed_ms)
        end
        local elapsed = clock() - start
        reading(diagnostic,"parentElapsedMs",elapsed)
        assert(natural(row.elapsed_ms), "Invalid supervisor elapsed time")
        elapsed = recheck(row.elapsed_ms,elapsed,diagnostic)
        assert(elapsed >= 0 and row.elapsed_ms <= elapsed + 1, "Invalid supervisor elapsed time")
        diagnostic.category = "capture-receipt"
        local streams = inspect(row.capture_status,row.pid,row.elapsed_ms,true)
        diagnostic.category = "log-extent"
        for _,item in ipairs(streams) do
            local log = path.join(dir,item.name .. ".log")
            assert(not os.islink(log) and os.isfile(log) and os.filesize(log) == item.bytes,
                   "Captured stream extent differs after drain")
        end
        return streams
    end
    return observe, drain
end
