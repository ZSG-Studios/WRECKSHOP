-- Pure function choice for focused inert controls; never invokes preparation.
function select_prepare(ctx,mode,owner)
    if ctx.steady_initial_window_entry==nil then return owner.prepare end
    assert(ctx.steady_initial_window_entry=="PairPermitF" and mode=="Steady" and
        ctx.command=="live-session" and not ctx.offline and ctx.host=="windows" and
        ctx.target=="windows" and type(owner.prepare_steady_initial_windows)=="function",
        "Selected ordinary Steady entry unavailable")
    return owner.prepare_steady_initial_windows
end
-- Internal prepared-operator route for the announced PairPermitF invocation.
-- It uses the ordinary parser, live-session scope, provider and shutdown path.
function run(ctx)
    assert(ctx.command=="live-session" and not ctx.offline and ctx.host=="windows" and
        ctx.target=="windows" and ctx.host_arch=="x86_64" and ctx.target_arch=="x86_64" and
        not ctx.slot and ctx.steady_initial_window_entry==nil and
        ctx.select_steady_initial_windows==nil and ctx.open_selected_steady_pair==nil,
        "Expected original selected Steady operator context")
    local count=0
    for _,arg in ipairs(ctx.args) do if arg=="--mode=Steady" then count=count+1 end end
    assert(count==1,"Selected Steady requires the ordinary exact mode argument")
    local protected=import("lib.lua.pcall",{anonymous=true})
    local launch=import("tools.pipeline.core.launch",{rootdir=ctx.root,anonymous=true})
    ctx.steady_initial_window_entry="PairPermitF"
    local ok,result=protected(launch.run,ctx)
    ctx.steady_initial_window_entry=nil
    ctx.select_steady_initial_windows=nil
    if not ok then raise("%s",result) end
    return result
end
