-- Offline: the order and every refusal of the replacement window (WS-002), on a
-- fake holder. No process is started. Without rejoin_window the import fails.
function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local module=import("tools.pipeline.domains.daybreak.rejoin_window",opt)
    local function refused(reason,action,...)
        local ok,cause=pcall(action,...)
        assert(not ok and tostring(cause):find(reason,1,true),"missing refusal: "..reason)
    end

    local inputs={{"tree","stage"},{"file","held"},{"file","server"},{"absent","assets"}}
    local function fixture()
        local f={sent={},log={},alive=true}
        f.start={common=true,seen={held=true},compare=nil,holder={hold=function(kind,file)
            table.insert(f.sent,kind.." "..file);table.insert(f.log,"hold")
        end}}
        f.e={role_start=f.start}
        f.build={
            confirm_role_start=function(e)
                table.insert(f.log,"check")
                if not f.alive then e.role_start.lost=true;assert(false,"held role inputs changed or holder lost") end
            end,
            end_role_start=function(e) table.insert(f.log,"release");e.role_start=nil end}
        f.window=module.open(f.build,f.e,"RejoinVariant")
        f.cheap=function() table.insert(f.log,"cheap") end
        f.full=function() table.insert(f.log,"full");return "checked" end
        f.read=function(file) table.insert(f.log,"read "..file) end
        f.same=function() table.insert(f.log,"compare");f.start.compare=nil end
        -- Each helper stops one step short of the next.
        f.hold=function() f.window.hold(inputs,"ticket",f.read) end
        f.verified=function() f.hold();f.window.verify(f.cheap,f.full) end
        f.armed=function() f.verified();f.window.compare(f.same);f.window.arm() end
        return f
    end

    refused("outside RejoinVariant",module.open,{},{},"Full")

    -- Extra inputs and the ticket are sent once each. The ticket is read only
    -- after the holder answered, and before B's complete check.
    local f=fixture()
    assert(f.window.verify(f.cheap,f.full)=="checked","complete check result lost before the hold")
    f.log={}
    f.hold()
    assert(#f.sent==4 and f.sent[4]=="file ticket","held inputs differ")
    assert(table.concat(f.log,",")=="hold,hold,hold,hold,check,read ticket","ticket read before the holder answered")
    assert(not f.window.ticket_read("ticket"),"read skipped before arming")
    assert(f.window.verify(f.cheap,f.full)=="checked","B's complete check did not run")
    f.log={}
    f.window.compare(f.same)
    assert(table.concat(f.log,",")=="check,compare,check","comparison not run under the answered hold")
    f.start.compare=true
    f.window.arm()
    assert(f.start.compare==nil,"replacement would repeat the comparison")
    f.log={}
    f.window.verify(f.cheap,f.full)
    assert(table.concat(f.log,",")=="check,cheap","armed window ran the complete check")
    assert(not f.window.ticket_read("other") and not f.window.ticket_read(nil),"another path skipped its read")
    assert(f.window.ticket_read("ticket"),"held ticket read again in the window")
    f.window.disarm()
    assert(not f.window.ticket_read("ticket"),"read skipped after the window")
    f.log={}
    f.window.verify(f.cheap,f.full)
    assert(table.concat(f.log,",")=="full","check after the window was not complete")
    f.log={}
    f.window.stopped(function() f.build.end_role_start(f.e) end)
    assert(table.concat(f.log,",")=="check,release","hold not asked once more before release")
    assert(f.window.close().after=="same","closing record differs")

    -- No complete check or comparison under the hold: never fall back in the window.
    f=fixture()
    refused("no completed verification",f.window.compare,f.same)
    f.hold()
    refused("no completed verification",f.window.compare,f.same)
    refused("no completed comparison",f.window.arm)
    f=fixture()
    f.verified()
    refused("no completed comparison",f.window.arm)
    refused("comparison did not run",f.window.compare,function() end)
    refused("no completed comparison",f.window.arm)

    f=fixture()
    refused("needs its ticket",f.window.hold,inputs)
    assert(#f.sent==0,"inputs sent without a ticket")
    f=fixture()
    f.start.common=nil
    refused("needs a role input holder",f.window.hold,inputs,"ticket",f.read)
    f=fixture()
    f.e.role_start=nil
    refused("needs a role input holder",f.window.hold,inputs,"ticket",f.read)
    -- A holder that never answers leaves the ticket unread.
    f=fixture()
    f.alive=false
    refused("holder lost",f.window.hold,inputs,"ticket",f.read)
    assert(f.log[#f.log]=="check","ticket read without an answered hold")

    -- A lost or replaced hold refuses at every later step.
    f=fixture()
    f.armed()
    f.alive=false
    refused("holder lost",f.window.verify,f.cheap,f.full)
    f=fixture()
    f.armed()
    f.alive=false
    refused("holder lost",f.window.ticket_read,"ticket")
    f=fixture()
    f.verified();f.window.compare(f.same)
    f.e.role_start={}
    refused("hold ended or replaced",f.window.arm)
    f=fixture()
    f.armed();f.window.disarm()
    f.alive=false
    refused("holder lost",f.window.stopped)
    refused("order differs",f.window.close)
    return true
end
