-- A layout copy may demonstrate a refusal. It cannot produce native proof.
-- The slot lease is re-read here because the master gives suites a fresh
-- context, without the driver's mutable environment or its slot fields.
local core = path.join(os.projectdir(),"tools/pipeline/core")
local data = import("data",{rootdir=core,anonymous=true})
local routes = {
    ["receipt-refused-world"]={name="native-world",route="world",count=35},
    ["receipt-refused-abi"]={name="native-abi",route="abi",count=6},
    ["check-missing-target"]={name="native-guests",route="test-suite",count=9}
}

local environment = "tools/pipeline/domains/build/environment.lua"
local catalog = "tools/pipeline/domains/build/catalog.json"
local proof = "tools/pipeline/domains/build/proof.lua"

-- These are data comparisons with the edits made by discovery/sandbox.lua.
-- In particular, never resolve an ordinary toolchain from a copied project.
local refusal = [[function resolve(ctx)
    assert(ctx.offline == true and ctx.cancelled() == false and ctx.run_id, "invalid refusal context")
    raise("toolchain refused %s/%s run %s", ctx.name, ctx.scope, ctx.run_id)
end
]]
local selector = [[function resolve(ctx)
    assert(ctx.offline and (ctx.command == "addons" or ctx.command == "check-addon"), "unexpected fixture command")
    return {root=ctx.root}
end
]]

local function ordinary(file)
    assert(os.isfile(file) and not os.islink(file),"Missing or linked layout input " .. file)
    return hash.sha256(file):upper()
end

-- Bind the copied selection to the discovery receipt captured before this case.
-- A matching parent file alone cannot substitute for its original source pin.
local function discovery(ctx,owner,id,parents,sources,options,manifest)
    local folder = path.directory(path.directory(ctx.root))
    local file = path.join(folder,"verification-sources.json")
    local digest = ordinary(file)
    local selected = data.read(file)
    assert(selected.suite == "discovery" and selected.scope == "suite" and data.is_array(selected.sources) and
           selected.run == path.filename(path.directory(folder)) and ctx.root == path.join(folder,id,"src"),
           "Wrong discovery refusal owner")
    local case = "tools/tests/suites/discovery/cases/" .. id .. ".lua"
    local sandbox = "tools/pipeline/domains/verification/discovery/sandbox.lua"
    for _,pin in ipairs(selected.sources) do
        assert(type(pin.sha256) == "string" and #pin.sha256 == 64 and pin.sha256:match("^[A-F0-9]+$") and
               not parents[pin.path],"Invalid or repeated discovery source pin")
        parents[pin.path] = pin.sha256
    end
    assert(parents[environment] and parents[catalog] and parents[proof] and
           parents["tools/pipeline/domains/backlog/refusal.lua"] and parents["tools/pipeline/core/slot.lua"],
           "Incomplete discovery refusal pins")
    return function()
        sources.check(options,manifest,selected.sources,"in discovery/" .. id)
        local result = path.join(folder,id,"verification.json")
        assert(ordinary(file) == digest and ordinary(path.join(owner,case)) == parents[case] and
               ordinary(path.join(owner,sandbox)) == parents[sandbox] and
               not os.exists(result) and not os.islink(result),"Changed or closed discovery refusal owner")
    end
end

local function copy_inputs(ctx, owner, entry, guest, parents)
    local seen,originals = {},{}
    for _,pin in ipairs(entry.sources) do
        local name = pin.path
        assert(not seen[name] and not path.is_absolute(name) and not name:find("..",1,true),
               "Invalid layout input " .. name)
        local parent,child = path.join(owner,name),path.join(ctx.root,name)
        -- Discovery pins shared readers before checkout. The child's own
        -- selection adds native declarations and referenced files. Never
        -- supply a missing discovery digest from current filesystem bytes.
        local original = parents[name] or pin.sha256
        table.insert(originals,{path=name,sha256=original})
        local expected
        if name == environment then
            expected = guest and selector or refusal
        elseif guest and name == proof then
            expected = 'function claim() raise("unexpected run claim") end\n'
        elseif guest and name == catalog then
            local count
            expected,count = io.readfile(parent,{encoding="binary"}):gsub('"Id": "zig"','"Id": "gone"',1)
            assert(count == 1,"Missing Zig compiler in layout parent")
        end
        assert(ordinary(child) == pin.sha256 and
               ((expected and io.readfile(child,{encoding="binary"}) == expected) or
                (not expected and original == pin.sha256)), "Changed native layout input " .. name)
        seen[name] = true
    end
    assert(seen[environment] and seen[catalog] and (not guest or seen[proof]) and
           seen["tools/pipeline/core/slot.lua"] and seen["tools/pipeline/domains/backlog/refusal.lua"],
           "Incomplete native layout pins")
    return originals
end

function admit(ctx)
    local slot = import("slot",{rootdir=core,anonymous=true})
    local id,stopped = slot.fixture(ctx.root)
    local route = assert(routes[id],"This slot fixture cannot enter native verification")
    assert(ctx.name == route.name and ctx.scope == "suite" and ctx.coordinator == "run.lua" and
           ctx.offline == true and ctx.diagnostic == false and ctx.can_execute == true and
           path.absolute(ctx.root) == path.absolute(os.projectdir()) and ctx.suite_dir == path.join(ctx.root,"tools/tests/suites",ctx.name) and
           not ctx.backlog_env and not ctx.slot and not ctx.data_root and not ctx.slot_driver and
           data.is_object(ctx.inputs) and table.empty(ctx.inputs) and not stopped() and ctx.cancelled() == false,
           "Unexpected isolated native selection")
    local base = path.normalize(os.getenv("WRECKSHOP_VALIDATION_DATA"))
    local owner = path.directory(path.directory(path.directory(base)))
    local run = ctx.run_id
    local compact = type(run) == "string" and run:gsub("%-", "")
    assert(compact and #compact == 32 and compact:match("^%x+$") and
           (run == compact or run == table.concat({compact:sub(1,8),compact:sub(9,12),compact:sub(13,16),
                                                   compact:sub(17,20),compact:sub(21)},"-")),
           "Missing native fixture run identity")
    local dir = ctx.root
    for _,part in ipairs({".data","validation","verification",run,"1-" .. ctx.name}) do
        dir = path.join(dir,part)
        assert(os.isdir(dir) and not os.islink(dir),"Invalid native fixture output")
    end
    assert(dir == ctx.work_dir,"Displaced native fixture output")
    local batch = path.directory(dir)
    local file = path.join(batch,"plan.json")
    local digest = ordinary(file)
    local plan = data.read(file)
    assert(plan.schema == 1 and plan.run == run and plan.route == route.route and plan.offline == true and
           plan.result == "incomplete" and plan.diagnostic == false and not plan.inputFileSha256 and
           plan.host == ctx.host and plan.target == ctx.target and plan.host_arch == ctx.host_arch and
           plan.target_arch == ctx.target_arch and data.is_array(plan.selections) and #plan.selections == 1,
           "Wrong native layout plan")
    local entry = plan.selections[1]
    assert(entry.suite == ctx.name and entry.run == run and entry.selection == 1 and entry.scope == "suite" and
           entry.result == "unstarted" and data.is_array(entry.observed) and #entry.observed == 0 and
           data.is_array(entry.completed) and #entry.completed == 0 and #ctx.cases == route.count and
           data.is_array(entry.requested) and #entry.requested == route.count and
           data.is_array(entry.sources) and #entry.sources > 0,"Incomplete native layout request")
    for i,row in ipairs(ctx.cases) do
        assert(entry.requested[i] == row.id,"Displaced native layout case " .. row.id)
    end
    local sources = import("verification_sources",{rootdir=core,anonymous=true})
    local parents = {}
    local registry = import("registry",{rootdir=core,anonymous=true})
    local options = {root=owner,host=ctx.host,target=ctx.target}
    local discovery_manifest = registry.read(path.join(owner,"tools/tests/suites/discovery"))
    local native_manifest = registry.read(path.join(owner,"tools/tests/suites",ctx.name))
    local check_parent = discovery(ctx,owner,id,parents,sources,options,discovery_manifest)
    local function confirm()
        check_parent()
        for _,name in ipairs({"result.json","selection-1.json"}) do
            local output = path.join(batch,name)
            assert(not os.exists(output) and not os.islink(output),"Already closed native fixture")
        end
        assert(not stopped() and ctx.cancelled() == false and ordinary(file) == digest,
               "Native refusal outlived or changed its parent")
        sources.check(ctx,ctx,entry.sources,"in native layout fixture")
        local originals = copy_inputs(ctx,owner,entry,id == "check-missing-target",parents)
        sources.check(options,native_manifest,originals,"against native layout owner")
        assert(not stopped() and ctx.cancelled() == false and ordinary(file) == digest,
               "Native layout cancelled or plan changed")
    end
    confirm()
    return confirm
end

function run(ctx,action,domain)
    if not os.getenv("WRECKSHOP_VALIDATION_SLOT") then return action(ctx,domain) end
    local confirm = admit(ctx)
    local failure
    try {
        function() action(ctx,domain) end,
        catch {function(reason) failure = tostring(reason) end}
    }
    confirm()
    assert(failure,"A native refusal fixture unexpectedly succeeded")
    raise("%s",failure)
end
