-- Static recipe input; this exercises the actual adapter, never a process provider.
function verify(ctx,variant,expected)
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local adapter=import("tools.pipeline.domains.daybreak.session_order",opt)
    local registry=data.read(path.join(ctx.root,"tools/pipeline/domains/gameplay/session/rejoin-plans.json"))
    local recipe=assert(registry.Variants[variant])
    local originals,snapshots={},{}
    for index,source in ipairs(recipe.steps) do
        local row={};for key,value in pairs(source) do row[key]=value end
        row.OriginalOrdinal=index;originals[index]=row; snapshots[index]={};for key,value in pairs(row) do snapshots[index][key]=value end
    end
    local input={mode="RejoinVariant",variant=variant}
    local rows=adapter.project(input,{Steps=originals})
    local seen,checked={},0
    local ops,complete=adapter.bind(ctx,input,function(kind,role,value,channel,row)
        assert(row.kind==kind and row.role==role and row.value==value,"dispatch changed projected boundary")
        local expected_channel
        if kind=="start" and role=="B" then expected_channel=variant=="concurrent-same-player" and "live-overlap" or "live-crash-original" end
        if kind=="start" and role=="BClean" then expected_channel="live-replacement" end
        assert(channel==expected_channel,"original channel binding differs")
        seen[#seen+1]=kind..":"..role..":"..tostring(value)
        return true
    end)
    assert(adapter.execute(rows,ops,function(row)
        checked=checked+1
        local original=assert(snapshots[row.source.OriginalOrdinal])
        assert(row.source~=originals[row.source.OriginalOrdinal],"projection leaked source table")
        for key,value in pairs(original) do assert(row.source[key]==value,"original prerequisite metadata lost") end
        for key,value in pairs(row.source) do assert(original[key]==value,"unexpected source metadata") end
        local derived=row.value=="variant-original-first-baseline" or row.value=="replacement-attempt" or
            row.value=="variant-replacement-final-recipient"
        assert(row.derived==derived,"derived boundary classification differs")
        return true
    end,function() raise("rejoin unexpectedly used generic observation") end)==true)
    assert(complete() and checked==#rows and #seen==#expected,"adapter order incomplete")
    for index,value in ipairs(expected) do assert(seen[index]==value,"independent expected boundary differs at "..index) end
    for index,snapshot in ipairs(snapshots) do
        for key,value in pairs(snapshot) do assert(originals[index][key]==value,"projection mutated original prerequisite") end
        for key,value in pairs(originals[index]) do assert(snapshot[key]==value,"projection added original prerequisite") end
    end
    -- Dispatch completion is not provider evidence or a runtime verdict.
    return true
end
