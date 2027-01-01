-- Source-only inert protocol coverage. This module never starts a role or reads a profile.
function run(ctx,work)
    local adapter=import("tools.pipeline.domains.daybreak.session_order",{rootdir=ctx.root,anonymous=true})
    local input={mode="Protocol"}
    local plan={Steps={
        {Action="Start",Role="Host"},
        {Action="Wait",Role="Host",Signal="host-ready"},
        {Action="Start",Role="A",Attempt=1,Script="original-a.txt",ScriptSha256=string.rep("A",64)},
        {Action="Wait",Role="A",Signal="a-baseline",ByTick=1020},
        {Action="Wait",Role="A",Signal="a-entry",Tick=1030},
        {Action="Wait",Role="A",Signal="a-held-inside",Tick=1184},
        {Action="Wait",Role="A",Signal="a-exit",Tick=1790},
        {Action="ProbeProtocol",Role="Incompatible",Attempt=1,BeforeTick=2500},
        {Action="Start",Role="B",Attempt=2,Player="B",Participant="B:2"},
        {Action="Wait",Role="B",Signal="b-first-join",ByTick=2500},
        {Action="Stop",Role="B",Attempt=2,Mode="Clean"},
        {Action="Stop",Role="A",Attempt=1,Mode="Clean"},
        {Action="Stop",Role="Host",Attempt=1,Mode="Clean"},
    }}
    local expected={
        "start:Host:1","barrier:Host:host-ready","start:A:1",
        "observe:A:a-baseline","observe:A:a-entry","observe:A:a-held-inside",
        "barrier:A:a-exit","start:Incompatible:1","barrier:Incompatible:protocol-refusal",
        "stop:Incompatible:CleanIfRunning","barrier:Host:protocol-host-after",
        "barrier:A:protocol-a-after","start:B:2","barrier:B:b-first-join",
        "stop:B:Clean","stop:A:Clean","stop:Host:Clean",
    }
    local sources={1,2,3,4,5,6,7,8,8,8,8,8,9,10,11,12,13}
    local function key(kind,role,value) return kind..":"..role..":"..tostring(value) end
    local projected=adapter.project(input,plan)
    assert(#projected==#expected,"Protocol adapter projected the wrong operation inventory")
    for index,row in ipairs(projected) do
        assert(key(row.kind,row.role,row.value)==expected[index],"Protocol projected operation/order differs")
        local original=plan.Steps[sources[index]]
        assert(row.source~=original,"Protocol projection reused mutable original step")
        for name,value in pairs(original) do
            assert(row.source[name]==value,"Protocol original prerequisite/script metadata lost")
        end
        for name,value in pairs(row.source) do
            assert(original[name]==value,"Protocol projection invented source metadata")
        end
        assert(row.derived==false,"Protocol unexpectedly used a rejoin-derived boundary")
    end
    local before_count,boundary_count,wait_count=0,0,0
    local current
    local ops,complete=adapter.bind(ctx,input,function(kind,role,value,channel,row)
        boundary_count=boundary_count+1
        assert(row==current and key(kind,role,value)==expected[before_count],
            "Protocol execution bypassed its qualified projected boundary")
        if role=="Incompatible" and kind=="start" then
            assert(channel=="live-candidate","Protocol lost original incompatible launch channel")
        else
            assert(channel==nil,"Protocol invented a launch channel")
        end
    end)
    assert(not complete(),"Protocol order completed without dispatch")
    assert(adapter.execute(projected,ops,function(row)
        before_count=before_count+1;current=row
        assert(row==projected[before_count],"Protocol prerequisite callback reordered rows")
        return true
    end,function(row)
        wait_count=wait_count+1
        assert(row==current and row.kind=="observe" and
            row.value==({"a-baseline","a-entry","a-held-inside"})[wait_count],
            "Protocol ordinary observation was skipped/reordered or became a lifecycle boundary")
        return true
    end)==true,"Protocol adapter dispatch did not complete")
    assert(before_count==17 and boundary_count==14 and wait_count==3 and complete(),
        "Protocol adapter/Launch ordered completion differs")
    assert(plan.Steps[1].Attempt==nil and plan.Steps[8].Action=="ProbeProtocol" and
        plan.Steps[9].Attempt==2 and plan.Steps[3].Script=="original-a.txt",
        "Protocol projection/execution mutated original source selection")
    assert(import("fixtures.protocol-provider",{rootdir=ctx.suite_dir,anonymous=true}).check(ctx,work),"Actual Protocol provider controls failed")
    -- Completion here concerns inert ordered dispatch only, never actual refusal/admission evidence.
    return true
end
