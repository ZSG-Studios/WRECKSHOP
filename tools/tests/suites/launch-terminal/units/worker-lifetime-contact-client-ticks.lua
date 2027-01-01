-- Offline: the ContactDenial runner stops no client before it has reported the
-- final authority tick. Rows are synthetic, the clock is fake and no process is
-- started.
local pcall=import("lib.lua.pcall",{anonymous=true})

-- reached[role] is the time in ms at which that client's row for tick 100
-- appears. Before that the client has only the row for tick 99.
local function wait(startup,reached,options)
    options=options or {}
    local now=1000
    local records={A={role="A"},B={role="B"}}
    local ok,problem=pcall(startup.await_client_ticks,records,
        function(record)
            if record.role==options.silent then return end
            local rows={{tick=99}}
            local at=reached[record.role]
            if at and now>=at then rows[2]={tick=100} end
            return rows
        end,100,
        function() assert(not options.exit_at or now<options.exit_at,"client exited") end,
        function() return now end,
        function(ms) assert(ms>0);now=now+ms end,options.deadline or 1000000)
    return ok,tostring(problem),now-1000
end

local function refused(problem,role)
    return problem:find("original contact client "..role.." did not reach the final authority tick",1,true)
end

function check(ctx)
    local startup=import("tools.pipeline.domains.daybreak.contact_startup",{rootdir=ctx.root,anonymous=true})

    local ok,problem,waited=wait(startup,{A=1000,B=1000})
    assert(ok and waited==0,"waited for clients that had the final tick: "..problem)
    for _,late in ipairs({"A","B"}) do
        local reached={A=1000,B=1000};reached[late]=1100
        ok,problem,waited=wait(startup,reached)
        assert(ok and waited==100,"late client "..late..": "..waited.." ms, "..problem)

        reached[late]=nil
        ok,problem,waited=wait(startup,reached)
        assert(not ok and waited==30000 and refused(problem,late),
            "absent tick of client "..late..": "..waited.." ms, "..problem)
    end
    ok,problem,waited=wait(startup,{A=1000,B=1000},{silent="B"})
    assert(not ok and refused(problem,"B"),"a client with no rows passed: "..problem)
    ok,problem,waited=wait(startup,{A=1000},{deadline=1100})
    assert(not ok and waited==100 and refused(problem,"B"),"wait passed the session deadline")
    ok,problem=wait(startup,{A=1000},{exit_at=1200})
    assert(not ok and problem:find("client exited",1,true),"a client exit was hidden: "..problem)
    return true
end
