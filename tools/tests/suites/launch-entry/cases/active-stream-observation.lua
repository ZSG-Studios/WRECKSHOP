function check(ctx, row, spec, work)
    assert(row.id == "active-stream-observation" and spec.kind == "active-streams", "Wrong active stream fixture")
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local streams = import("tools.pipeline.domains.launch.streams",opts)
    local pcall = import("lib.lua.pcall",{anonymous=true})
    local snapshot = path.join(work,"streams.json")
    local stdout = path.join(work,"stdout.log")
    io.writefile(stdout,"")
    io.writefile(path.join(work,"stderr.log"),"")

    local capture, pid = "active-stream-control", 93
    local json = import("core.base.json",{anonymous=true})
    local start, elapsed, pauses = 1000, 838, 0
    local timing = {
        host="windows",
        clock=function() return start + elapsed end,
        pause=function(ms)
            assert(ms == 16 and pauses == 0, "Unexpected active clock resample")
            elapsed, pauses = 854, pauses + 1
        end
    }
    local observe = streams.monitor(data,capture,work,start,timing)
    local function sample()
        return {schema=1,pid=pid,capture=capture,sequence=5,elapsed_ms=841,final=false,
            streams={{name="stdout",state="open",bytes=0},{name="stderr",state="open",bytes=0}}}
    end
    -- Replace only the case-owned snapshot to model successive publications.
    local function publish(row)
        io.writefile(snapshot,json.encode(row,{pure=true}) .. "\n",{encoding="binary"})
    end
    local function verify_observation(row,diagnostic,first,recheck)
        assert(diagnostic.captureElapsedMs == row.elapsed_ms and diagnostic.sequence == row.sequence and
               diagnostic.parentElapsedMs == first and diagnostic.parentRecheckElapsedMs == recheck,
               "Wrong active capture diagnostic")
    end
    local function accepted(row,recheck)
        publish(row)
        local diagnostic, first = {}, elapsed
        local pumps = observe(pid,diagnostic)
        verify_observation(row,diagnostic,first,recheck)
        assert(diagnostic.category == "active-stream-state" and diagnostic.stdoutState == "open" and
               diagnostic.stderrState == "open" and diagnostic.cancelMarker == false and #pumps == 2,
               "Missing active stream status")
        for _, pump in ipairs(pumps) do
            assert(pump.IsFaulted == false and pump.IsCanceled == false and pump.IsCompleted == false,
                   "Open capture was reported unavailable")
        end
    end
    local function refused(row,message,category,reader)
        publish(row)
        local diagnostic, first, prior_pauses = {}, elapsed, pauses
        local ok, err = pcall(reader or observe,pid,diagnostic)
        assert(not ok and tostring(err):find(message,1,true) and diagnostic.category == category,
               "Wrong active stream refusal: " .. message)
        assert(pauses == prior_pauses, "Retried an invalid active observation")
        verify_observation(row,diagnostic,first,nil)
    end

    accepted(sample(),854)
    assert(pauses == 1, "Missing bounded active resample")
    accepted(sample())

    elapsed = 3842
    refused(sample(),"Stale stream observation","active-clock")
    elapsed = 854
    local future = sample()
    future.sequence, future.elapsed_ms = 6, 1000
    refused(future,"Stale stream observation","active-clock")
    elapsed = 838
    local bounded = streams.monitor(data,capture,work,start,{
        host="windows",clock=timing.clock,pause=timing.pause,deadline=start+854
    })
    refused(sample(),"Stale stream observation","active-clock",bounded)
    elapsed = 854
    io.writefile(snapshot,"{",{encoding="binary"})
    local invalid_json = {}
    local decoded = pcall(observe,pid,invalid_json)
    assert(not decoded and invalid_json.category == "active-snapshot-json" and
           invalid_json.snapshotReadAttempts == 1 and invalid_json.sequence == nil and
           invalid_json.captureElapsedMs == nil and pauses == 1,
           "Malformed active snapshot reached timestamp checks or retry")
    local displaced = sample()
    displaced.capture = "other-capture"
    refused(displaced,"Invalid stream observation","active-receipt")
    displaced = sample()
    displaced.pid = pid + 1
    refused(displaced,"Invalid stream observation","active-receipt")

    io.writefile(stdout,"abcd")
    local changed = sample()
    changed.streams[1].bytes = 4
    refused(changed,"Changed closed or reused stream observation","active-receipt")
    local newer = sample()
    newer.sequence, newer.elapsed_ms = 6, 850
    newer.streams[1].bytes = 3
    accepted(newer)

    publish(sample())
    local function unavailable() return nil end
    local function read_fixture(file,options) return io.readfile(file,options) end
    local function read_case(read_first,read_second,deadline,after_pause,after_retry_read)
        local now, reads, waits = 1854, 0, 0
        local timing = {host="windows",deadline=deadline,clock=function() return now end,
            pause=function(ms)
                assert(ms == 2 and waits == 0,"Unexpected active snapshot retry delay")
                waits, now = waits + 1, after_pause or now + ms
            end,
            read=function(file,options)
                assert(file == snapshot and options.encoding == "binary","Wrong active snapshot read")
                reads = reads + 1
                if reads == 1 then return read_first(file,options) end
                local raw = read_second(file,options)
                now = after_retry_read or now
                return raw
            end}
        local inspect = streams.monitor(data,capture,work,start,timing)
        local diagnostic = {}
        local ok, result = pcall(inspect,pid,diagnostic)
        assert(diagnostic.snapshotReadAttempts == reads,"Wrong snapshot attempt count")
        return ok, result, diagnostic, reads, waits
    end
    local function read_failure(message,deadline,after_pause,want_reads,want_waits)
        local ok, result, diagnostic, reads, waits =
            read_case(unavailable,unavailable,deadline,after_pause)
        assert(not ok and tostring(result):find(message,1,true) and diagnostic.category == "active-snapshot-read" and
               diagnostic.sequence == nil and reads == want_reads and waits == want_waits,
               "Wrong active snapshot read refusal: " .. message)
    end
    local function recover(first)
        local ok, pumps, diagnostic, reads, waits = read_case(first,read_fixture,1880)
        assert(ok and #pumps == 2 and diagnostic.category == "active-stream-state" and
               diagnostic.sequence == 5 and diagnostic.captureElapsedMs == 841 and
               diagnostic.parentElapsedMs == 856 and reads == 2 and waits == 1,
               "Active snapshot did not recover from a transient read failure")
    end
    local injected_message = "fixture read unavailable"
    local intended_failure = false
    recover(function()
        local ok, failure = pcall(function() raise(injected_message) end)
        intended_failure = not ok and tostring(failure):find(injected_message, 1, true) ~= nil
        raise("%s", tostring(failure))
    end)
    assert(intended_failure, "Active snapshot did not receive the intended fixture read error")
    recover(unavailable)
    read_failure("Active stream snapshot unavailable",1880,nil,2,1)
    read_failure("Active stream snapshot unavailable",1870,nil,1,0)
    read_failure("Stream snapshot read deadline expired",1880,1880,1,1)
    local ok, result, diagnostic, reads, waits = read_case(unavailable,read_fixture,1880,nil,1880)
    assert(not ok and tostring(result):find("Stream snapshot read deadline expired",1,true) and
           diagnostic.category == "active-snapshot-read" and diagnostic.sequence == nil and
           reads == 2 and waits == 1,"A successful retry read crossed the active snapshot deadline")

    local short = sample()
    short.sequence, short.elapsed_ms = 7, 857
    short.streams[1].bytes = 5
    refused(short,"Active capture lost its log or observed bytes","active-log-extent")
    return true
end
