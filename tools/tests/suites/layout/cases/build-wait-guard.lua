-- A child wait on Xmake's scheduler can abort the whole coordinator. The shared
-- guard must take the wait off the scheduler and change nothing else.
function check(ctx)
    local build = import("domains.build.process", {
        rootdir=path.join(ctx.root, "tools/pipeline"), anonymous=true
    })
    local scheduler = import("core.base.scheduler", {anonymous=true})
    local protected = import("lib.lua.pcall", {anonymous=true})
    local function task() return scheduler.co_running() and true or false end
    -- Without a task here the two checks below would prove nothing.
    assert(task(), "case no longer runs inside a scheduler task")
    assert(build.guarded("windows", task) == false, "guarded wait stayed on the scheduler")
    assert(build.guarded("linux", task) == true, "guard changed a host without the fault")

    local first, second, third = build.guarded("windows", function() return 1, nil, 3 end)
    assert(first == 1 and second == nil and third == 3, "guard changed the wait result")

    local calls = 0
    local ok, reason = protected(function()
        build.guarded("windows", function()
            calls = calls + 1
            raise("first failure")
        end)
    end)
    assert(not ok and tostring(reason):find("first failure", 1, true), "guard replaced the first failure")
    assert(calls == 1, "guard repeated a failed wait")

    -- A real child, so Xmake's process call still finds its sandbox in the guard.
    local text = build.guarded(ctx.host, function()
        local output = os.iorunv(os.programfile(), {"--version"})
        return output
    end)
    assert(text and text:find("xmake", 1, true), "guarded child output was lost")
    return true
end
