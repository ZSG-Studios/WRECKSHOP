-- A PID alone may be reused. Each child also owns a fresh capture identity.
local function natural(n)
    return type(n) == "number" and n >= 0 and n % 1 == 0 and n <= 9007199254740991
end

function tracker(data,capture)
    local last
    return function(row,pid,elapsed,final)
        assert(data.is_object(row) and row.schema == 1 and row.capture == capture and
               natural(pid) and pid > 0 and row.pid == pid and row.final == final and
               natural(row.sequence) and row.sequence > 0 and natural(row.elapsed_ms) and
               data.is_array(row.streams) and #row.streams == 2, "Invalid stream observation")
        -- Live observations refresh every 200 ms. Include supervisor startup
        -- and scheduling in the allowed lag. A completed drain is immutable.
        assert(row.elapsed_ms <= elapsed + 1 and (final or elapsed - row.elapsed_ms <= 3000),
               "Stale stream observation")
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
        last = row
        return row.streams
    end
end

function monitor(data,capture,dir,start)
    local inspect = tracker(data,capture)
    local function observe(pid)
        local row = data.read(path.join(dir,"streams.json"))
        local streams = inspect(row,pid,os.mclock()-start,false)
        local pumps = {}
        for i,item in ipairs(streams) do
            local file = path.join(dir,item.name .. ".log")
            assert(not os.islink(file) and os.isfile(file) and os.filesize(file) >= item.bytes,
                   "Active capture lost its log or observed bytes")
            pumps[i] = {IsFaulted=item.state == "faulted", IsCanceled=os.exists(path.join(dir,"cancel")) == true,
                        IsCompleted=item.state == "closed" or item.state == "flushing"}
        end
        return pumps
    end
    local function drain(row)
        assert(natural(row.elapsed_ms) and row.elapsed_ms <= os.mclock()-start+1, "Invalid supervisor elapsed time")
        local streams = inspect(row.capture_status,row.pid,row.elapsed_ms,true)
        for _,item in ipairs(streams) do
            local log = path.join(dir,item.name .. ".log")
            assert(not os.islink(log) and os.isfile(log) and os.filesize(log) == item.bytes,
                   "Captured stream extent differs after drain")
        end
        return streams
    end
    return observe, drain
end
