-- Offline: the Full control hold window over the real hold functions and a fake
-- holder. No process is started. Without control_window the import fails.
-- It does not run binding(): that needs a built helper and roles.
function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local build=import("tools.pipeline.domains.build.private_files",opt)
    local windows=import("tools.pipeline.domains.daybreak.control_window",opt)
    local function refused(reason,action,...)
        local ok,cause=pcall(action,...)
        assert(not ok and tostring(cause):find(reason,1,true),"missing refusal: "..reason)
    end

    local same,checks,closed=true,0,0
    local holder={check=function() checks=checks+1;return same end,close=function() closed=closed+1;return true end}
    local function open_holder() return holder end
    local e,full,held={},0,0
    -- Stands for binding(): a held answer asks the holder, an unheld one is complete.
    local function verify()
        if e.role_start then build.confirm_role_start(e);held=held+1 else full=full+1 end
    end
    local window=windows.new(build,{},e,verify,open_holder)

    -- Outside the window every operation is verified completely.
    assert(not window.active(),"window open before open")
    window.refuse_start()
    verify()
    assert(full==1 and held==0 and checks==0,"outside operation reused a hold")
    refused("no open control window",window.close)
    refused("outlasts the role input holder",window.open,240001)
    assert(e.role_start==nil and checks==0,"refused window opened a holder")

    local times={}
    window.open(240000,times)
    assert(times.holderReadyMs and times.verifiedMs,"opening times not recorded")
    assert(window.active() and held==1 and full==1,"window did not verify under its hold")
    verify()
    assert(held==2 and checks==2,"held operation did not ask the holder")
    refused("role start inside the control window",window.refuse_start)
    refused("free role input hold",window.open,0)

    -- The end asks the holder, releases it and verifies completely again.
    window.close(times)
    assert(times.closingMs and times.reverifiedMs,"closing times not recorded")
    assert(not window.active() and closed==1 and checks==3 and full==2 and e.role_start==nil,
        "window end did not release and verify")

    -- A changed input inside the window refuses, and stays refused.
    window.open(0)
    same=false
    refused("held role inputs changed or holder lost",verify)
    same=true
    refused("held role inputs changed or holder lost",verify)
    refused("held role inputs changed or holder lost",window.close)
    assert(window.active() and full==2,"refused window fell back to an unheld check")
    window.drop();build.end_role_start(e)
    assert(not window.active() and closed==2,"cleanup did not end the hold")

    -- A hold ended or replaced by someone else refuses.
    window.open(0)
    build.end_role_start(e)
    refused("ended or replaced",window.active)
    build.begin_role_start({},e,open_holder)
    refused("ended or replaced",window.active)
    window.drop()
    refused("free role input hold",window.open,0)
    build.end_role_start(e)

    -- No holder available: the window refuses before any verification.
    local bare={}
    local none=windows.new(build,{},bare,function() raise("verified without a holder") end)
    refused("needs a role input holder",none.open,0)
    return true
end
