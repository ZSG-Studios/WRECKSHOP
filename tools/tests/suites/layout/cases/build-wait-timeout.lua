-- Exercise the same pre-cleanup decision used by the build process runner.
function check(ctx)
    local process = import("domains.build.process", {
        rootdir=path.join(ctx.root, "tools/pipeline"), anonymous=true
    })
    local protected = import("lib.lua.pcall", {anonymous=true})
    local function control(timeout, done, start_error, wait_error)
        local waited, expired = 0, 0
        local ok, finished, status = protected(function()
            return process.await_exit(function(limit)
                waited = waited + 1
                assert(limit == (timeout or -1), "Changed wait limit")
                if wait_error then raise("wait failed") end
                return done, 12
            end, {
                timeout=timeout,
                started=function() if start_error then raise("start callback failed") end end,
                expired=function() expired = expired + 1 end
            })
        end)
        assert(waited == (start_error and 0 or 1), "Unexpected wait after start")
        assert(ok == (not start_error and not wait_error), "Unexpected wait outcome")
        -- A failure counts only for its own reason, never for another error.
        if not ok then
            local reason = start_error and "start callback failed" or "wait failed"
            assert(tostring(finished):find(reason, 1, true), "Refused for another reason than " .. reason)
        end
        if ok then assert(finished == done and status == 12, "Changed wait result") end
        assert(expired == (ok and done == 0 and timeout and timeout > 0 and 1 or 0),
               "Timeout must come from a pending timed wait")
    end
    control(3000, 0, false, false)
    control(3000, 1, false, false)
    control(3000, nil, true, false)
    control(3000, nil, false, true)
    control(3000, -1, false, false)
    control(0, 0, false, false)
    control(nil, 0, false, false)

    local kills, reaps = 0, 0
    local ok, reason = protected(function()
        process.stop_pending(function()
            kills = kills + 1
            raise("kill failed")
        end, function(limit)
            reaps = reaps + 1
            assert(limit == 5000, "Changed cleanup wait limit")
            return 1, 12
        end)
    end)
    assert(kills == 1 and reaps == 1, "Termination failure skipped the bounded reap")
    assert(not ok and tostring(reason):find("native process termination failed", 1, true),
           "Successful reap hid the termination failure")
    return true
end
