-- Inert dispatch control: a false original prerequisite must stop before the next role operation.
function run(ctx)
    local opts={rootdir=ctx.root,anonymous=true}
    local adapter=import("tools.pipeline.domains.daybreak.session_order",opts)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local input={mode="Protocol"}
    local plan={Steps={
        {Action="Start",Role="Host",Attempt=1},
        {Action="Wait",Role="Host",Signal="host-ready"},
        {Action="Start",Role="A",Attempt=1},
        {Action="Wait",Role="A",Signal="a-baseline",ByTick=10},
        {Action="Wait",Role="A",Signal="a-exit",Tick=20},
        {Action="ProbeProtocol",Role="Incompatible",Attempt=1},
        {Action="Start",Role="B",Attempt=2},
        {Action="Wait",Role="B",Signal="b-first-join",ByTick=30},
        {Action="Stop",Role="B",Mode="Clean"},
        {Action="Stop",Role="A",Mode="Clean"},
        {Action="Stop",Role="Host",Mode="Clean"},
    }}
    local rows=adapter.project(input,plan)
    assert(rows[3].kind=="start" and rows[3].role=="A","Original prerequisite target changed")
    local calls,before_calls,wait_calls=0,0,0
    local ops,complete=adapter.bind(ctx,input,function(kind,role,value)
        calls=calls+1
        if calls==1 then assert(kind=="start" and role=="Host" and value==1)
        else assert(calls==2 and kind=="barrier" and role=="Host" and value=="host-ready") end
    end)
    local dispatched=false
    local ok,err=pcall(function()
        dispatched=adapter.execute(rows,ops,function(row)
            before_calls=before_calls+1
            return row~=rows[3]
        end,function()
            wait_calls=wait_calls+1
            return true
        end)
    end)
    assert(not ok and tostring(err):find("Original step prerequisite unavailable",1,true),
        "False prerequisite did not produce the original refusal")
    assert(calls==2 and before_calls==3 and wait_calls==0,
        "Dispatch continued or observed a row after prerequisite refusal")
    assert(dispatched==false and not complete(),"Refused prerequisite gained dispatch/order completion")
    return true
end
