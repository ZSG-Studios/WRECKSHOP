-- Selected concurrent recipe: 14 plan steps project to 17 lifecycle boundaries.
function run(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local fixture=import("tools.tests.suites.launch-terminal.fixtures.session-adapter-rejoin",opt)
    local expected={
        "start:Host:1",
        "barrier:Host:host-ready",
        "start:A:1",
        "barrier:A:variant-a-first-baseline",
        "start:B:1",
        "barrier:B:variant-original-first-baseline",
        "barrier:B:original-holds-after-entry",
        "start:BClean:2",
        "barrier:BClean:replacement-attempt",
        "barrier:Host:overlap-retired-old-generation",
        "barrier:BClean:replacement-first-baseline",
        "barrier:Host:single-generation-effect",
        "barrier:BClean:variant-replacement-final-recipient",
        "stop:B:CleanIfRunning",
        "stop:BClean:Clean",
        "stop:A:Clean",
        "stop:Host:Clean",
    }
    local data=import("tools.pipeline.core.data",opt)
    local registry=data.read(path.join(ctx.root,"tools/pipeline/domains/gameplay/session/rejoin-plans.json"))
    assert(#registry.Variants["concurrent-same-player"].steps==14,"concurrent recipe must have fourteen steps")
    assert(fixture.verify(ctx,"concurrent-same-player",expected)==true,"missing concurrent adapter result")
    local orders=import("tools.pipeline.domains.launch.role_order",opt)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local input={mode="RejoinVariant",variant="concurrent-same-player"}
    local function boundary(text)
        local kind,role,value=text:match("^([^:]+):([^:]+):(.+)$")
        assert(kind and role and value,"invalid independent boundary")
        return kind,role,kind=="start" and tonumber(value) or value
    end
    local function refusal(label,index,wrong)
        local perform,complete=orders.bind(input)
        local calls=0
        local function action() calls=calls+1;return true end
        for i=1,index-1 do
            local kind,role,value=boundary(expected[i])
            assert(perform(kind,role,value,action)==true)
        end
        local kind,role,value=boundary(wrong)
        local ok,cause=pcall(function() perform(kind,role,value,action) end)
        assert(not ok and tostring(cause):find("Unexpected role operation or attempt",1,true),
            "missing concurrent order refusal: "..label)
        assert(calls==index-1 and not complete(),"refused concurrent boundary dispatched or completed: "..label)
    end
    refusal("missing passive A",3,"start:B:1")
    refusal("wrong passive A attempt",3,"start:A:2")
    refusal("missing A first baseline",4,"start:B:1")
    refusal("original B requires CleanIfRunning",14,"stop:B:Crash")
    refusal("replacement cannot stop before original",14,"stop:BClean:Clean")
    refusal("A cannot stop before replacement",15,"stop:A:Clean")
    refusal("A requires clean stop",16,"stop:A:Crash")
    refusal("Host cannot stop before A",16,"stop:Host:Clean")
    local perform,complete=orders.bind(input)
    for index,text in ipairs(expected) do
        assert(not complete(),"concurrent order completed before its final boundary")
        local kind,role,value=boundary(text)
        assert(perform(kind,role,value,function() return true end)==true)
        assert(complete()==(index==#expected),"concurrent closure differs")
    end
    return true
end
