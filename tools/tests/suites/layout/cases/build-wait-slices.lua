-- Repeated timed waits on one child through Xmake's scheduler register it once
-- per slice. When it exits, the leftover copies can stop the poller for good, so
-- every later scheduler wait in that process fails.

-- A stopped poller cannot recover, so the loop runs in its own Xmake process.
local PROBE = [[
function main(root, child)
    local process = import("core.base.process")
    local scheduler = import("core.base.scheduler")
    local build = import("domains.build.process", {rootdir=path.join(root, "tools/pipeline"), anonymous=true})
    assert(scheduler.co_running(), "probe is not in a scheduler task")
    local function run(action) return build.guarded(os.host(), action) end
    local proc = assert(process.openv(os.programfile(), {"lua", child}), "no child")
    local exited, status, slices = 0, nil, 0
    while exited == 0 do
        exited, status = run(function() return proc:wait(20) end)
        slices = slices + 1
    end
    assert(exited == 1 and status == 0, "child failed")
    assert(slices > 1, "no wait timed out")
    run(function() return proc:close() end)
    os.sleep(50)
    os.sleep(50)
    print("probe done after " .. slices .. " waits")
end
]]

function check(ctx, row, work_dir)
    local build = import("domains.build.process", {
        rootdir=path.join(ctx.root, "tools/pipeline"), anonymous=true
    })
    -- The two slice loops that could cause the fault must keep every wait guarded.
    for _, name in ipairs({"rendering/runner.lua", "backlog/world_probe.lua"}) do
        local source = io.readfile(path.join(ctx.root, "tools/pipeline/domains", name))
        local waits = 0
        for line in source:gmatch("[^\r\n]+") do
            if line:find(":wait(", 1, true) then
                assert(line:find("build.guarded(", 1, true), "unguarded wait in " .. name .. ": " .. line)
                waits = waits + 1
            end
        end
        assert(waits > 0, "no wait found in " .. name)
    end

    local probe, child = path.join(work_dir, "probe.lua"), path.join(work_dir, "child.lua")
    io.writefile(probe, PROBE)
    io.writefile(child, "function main() os.sleep(1000) end\n")
    local out, err = path.join(work_dir, "probe.out"), path.join(work_dir, "probe.err")
    local code = build.guarded(ctx.host, function()
        local status = os.execv(os.programfile(), {"lua", probe, ctx.root, child},
            {try = true, timeout = 60000, curdir = ctx.root, stdout = out, stderr = err})
        return status
    end)
    local text = (os.isfile(out) and io.readfile(out) or "") .. (os.isfile(err) and io.readfile(err) or "")
    assert(code == 0 and text:find("probe done", 1, true),
           "guarded slice loop failed: " .. tostring(code) .. " " .. text)
    return true
end
