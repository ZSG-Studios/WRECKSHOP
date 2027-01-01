function check(ctx, row, spec, work)
    assert(row.id == "rapid-terminal-stream-drain" and spec.kind == "terminal-stream-drain",
           "Wrong terminal stream fixture")
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local streams = import("tools.pipeline.domains.launch.streams",opts)
    local pcall = import("lib.lua.pcall",{anonymous=true})
    local stdout = path.join(work,"stdout.log")
    local stderr = path.join(work,"stderr.log")
    local live = path.join(work,"streams.json")
    assert(not os.exists(live) and not os.islink(live), "Expected terminal-only capture")
    io.writefile(stdout,string.rep("x",25))
    io.writefile(stderr,"")

    local function terminal()
        return {
            pid=93, code=0, elapsed_ms=49,
            capture_status={schema=1,pid=93,capture="rapid-terminal-control",sequence=1,final=true,elapsed_ms=49,
                streams={{name="stdout",state="closed",bytes=25},{name="stderr",state="closed",bytes=0}}}
        }
    end
    local function drain(next_sample)
        local start, pauses, sample = 1000, 0, 46
        local timing = {
            host="windows",
            clock=function() return start + sample end,
            pause=function(ms)
                assert(ms == 16 and pauses == 0, "Unexpected terminal clock resample")
                pauses, sample = pauses + 1, next_sample or 62
            end
        }
        local _, finish = streams.monitor(data,"rapid-terminal-control",work,start,timing)
        return finish, function() return pauses end
    end
    local function verify_timing(diagnostic, row, recheck)
        assert(diagnostic.terminalElapsedMs == row.elapsed_ms and
               diagnostic.captureElapsedMs == row.capture_status.elapsed_ms and
               diagnostic.parentElapsedMs == 46 and diagnostic.parentRecheckElapsedMs == recheck,
               "Wrong terminal clock diagnostic")
    end
    local function accepted(row)
        local finish, pauses = drain()
        local diagnostic = {}
        local closed = finish(row,diagnostic)
        assert(pauses() == 1 and #closed == 2 and closed[1].state == "closed" and closed[1].bytes == 25 and
               closed[2].state == "closed" and closed[2].bytes == 0, "Missing terminal-only stream proof")
        verify_timing(diagnostic,row,62)
    end
    local function refused(row, message, category, expected_pauses, recheck)
        local finish, pauses = drain(recheck)
        local diagnostic = {}
        local ok, err = pcall(finish,row,diagnostic)
        assert(not ok and tostring(err):find(message,1,true), "Wrong terminal refusal: " .. message)
        assert(diagnostic.category == category and pauses() == expected_pauses,
               "Wrong terminal refusal diagnostic or clock sample count")
        verify_timing(diagnostic,row,recheck)
    end
    local function at_elapsed(ms)
        local row = terminal()
        row.elapsed_ms, row.capture_status.elapsed_ms = ms, ms
        return row
    end

    accepted(terminal())
    accepted(at_elapsed(63))
    refused(terminal(),"Invalid supervisor elapsed time","terminal-clock",1,46)
    refused(at_elapsed(64),"Invalid supervisor elapsed time","terminal-clock",0)
    refused(at_elapsed(1000),"Invalid supervisor elapsed time","terminal-clock",0)
    local inverted = terminal()
    inverted.capture_status.elapsed_ms = 50
    refused(inverted,"Stale stream observation","capture-receipt",1,62)
    local later = terminal()
    later.capture_status.elapsed_ms = 53
    refused(later,"Stale stream observation","capture-receipt",1,62)
    local displaced = terminal()
    displaced.capture_status.pid = 94
    refused(displaced,"Invalid stream observation","capture-receipt",1,62)
    io.writefile(stdout,string.rep("x",24))
    refused(terminal(),"Captured stream extent differs after drain","log-extent",1,62)
    return true
end
