-- This is the one copied Launch fixture that may reach the deliberately
-- refusing resolver. It never enters workspace.selected or process.start.
local pcall = import("lib.lua.pcall",{anonymous=true})
local maps = import("maps",{rootdir=os.scriptdir(),anonymous=true})
local provider = "tools/pipeline/domains/build/environment.lua"
local fixture = "receipt-refused-startup"
local refusal = [[function resolve(ctx)
    assert(ctx.offline == true and ctx.cancelled() == false and ctx.run_id, "invalid refusal context")
    raise("toolchain refused %s/%s run %s", ctx.name, ctx.scope, ctx.run_id)
end
]]

local function digest(file)
    assert(os.isfile(file) and not os.islink(file),"Missing or linked startup fixture input")
    return hash.sha256(file):upper()
end

local function parent(ctx,data,sources)
    local base = path.normalize(assert(os.getenv("WRECKSHOP_VALIDATION_DATA"),"No validation copy owner"))
    local owner = path.directory(path.directory(path.directory(base)))
    local folder = path.directory(path.directory(ctx.root))
    local run = path.filename(path.directory(folder))
    assert(path.is_absolute(base) and run:match("^[%w_.%-]+$") and run ~= "." and run ~= ".." and
           ctx.root == path.join(base,"testing/workspace/discovery",run,"discovery",fixture,"src") and
           ctx.root == path.absolute(os.projectdir()),"Unknown copied startup root")
    local slot = import("tools.pipeline.core.slot",{rootdir=ctx.root,anonymous=true})
    local id,stopped = slot.fixture(ctx.root)
    assert(id == fixture and not stopped(),"Inactive discovery startup fixture")
    local file = path.join(folder,"verification-sources.json")
    local hash = digest(file)
    local parent = data.read(file)
    assert(parent.suite == "discovery" and parent.run == run and parent.scope == "suite" and
           data.is_array(parent.sources),"Wrong discovery parent claim")
    local registry = import("tools.pipeline.core.registry",{rootdir=ctx.root,anonymous=true})
    local discovery = registry.read(path.join(owner,"tools/tests/suites/discovery"))
    local options = {root=owner,host=ctx.host,target=ctx.target}
    sources.check(options,discovery,parent.sources,"before copied startup refusal")
    local pins = {}
    for _,entry in ipairs(parent.sources) do
        assert(not pins[entry.path],"Repeated discovery source pin")
        pins[entry.path] = entry.sha256
    end
    local case = "tools/tests/suites/discovery/cases/" .. fixture .. ".lua"
    local sandbox = "tools/pipeline/domains/verification/discovery/sandbox.lua"
    local result = path.join(folder,fixture,"verification.json")
    assert(pins[provider] and pins["tools/pipeline/domains/launch/refusal.lua"] and
           pins["tools/pipeline/core/slot.lua"] and pins["tools/pipeline/core/slot_fixture.lua"],
           "Missing discovery parent sources")
    return options,pins,function()
        assert(not stopped() and ctx.cancelled() == false and digest(file) == hash and
               not os.exists(result) and not os.islink(result) and digest(path.join(owner,case)) == pins[case] and
               digest(path.join(owner,sandbox)) == pins[sandbox],"Startup fixture lease changed")
    end
end

local function inputs(ctx,plan,data,focused)
    local options = table.copy(ctx)
    if not focused then
        assert(plan.inputFileSha256 == nil and maps.empty(ctx.inputs),"Unexpected startup fixture inputs")
        return options
    end
    local file = path.join(ctx.root,"refusal-input.json")
    assert(type(plan.inputFileSha256) == "string" and digest(file) == plan.inputFileSha256:upper(),
           "Wrong focused startup fixture input")
    local slot_fixture = import("tools.pipeline.core.slot_fixture",{rootdir=ctx.root,anonymous=true})
    slot_fixture.control(data.read(file))
    slot_fixture.control({[ctx.name]=ctx.inputs})
    options.input_file,options.input_digest = file,plan.inputFileSha256
    return options
end

-- Discovery pins shared readers before dispatch. The startup plan adds its
-- selected cases, native sources and golden inputs when the copy is ready.
-- Reconcile both inventories against the same selection in the owner tree.
local function owner_inputs(ctx,owner,pins,entry,focused)
    local selection = {name=ctx.name,cases=ctx.cases,suite_dir=path.join(owner.root,"tools/tests/suites",ctx.name)}
    local expected,seen = {},{}
    for _,pin in ipairs(entry.sources) do
        local name = pin.path
        assert(not seen[name],"Repeated startup refusal source")
        seen[name] = true
        if name ~= "<input-file>" then
            assert(not path.is_absolute(name) and not name:find("..",1,true),"Invalid startup refusal source")
            local sha = name == provider and pins[provider] or pin.sha256
            assert(not pins[name] or pins[name] == sha,"Startup copy differs from discovery input " .. name)
            table.insert(expected,{path=name,sha256=sha})
        end
    end
    assert(seen[provider] and seen["tools/pipeline/domains/launch/refusal.lua"] and
           (seen["<input-file>"] == true) == focused,"Incomplete startup refusal sources")
    return selection,expected
end

function bind(ctx)
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local sources = import("tools.pipeline.core.verification_sources",opts)
    local owner,pins,current = parent(ctx,data,sources)
    local focused,run = ctx.scope == "case",ctx.run_id
    local compact = type(run) == "string" and run:gsub("%-","")
    assert(ctx.name == "launch-startup" and (focused or ctx.scope == "suite") and
           ctx.coordinator == "run.lua" and ctx.suite_dir == path.join(ctx.root,"tools/tests/suites/launch-startup") and
           ctx.offline == true and ctx.can_execute == true and ctx.diagnostic == false and
           not ctx.slot and not ctx.data_root and not ctx.slot_driver and not ctx._launch_environment and
           compact and #compact == 32 and compact:match("^%x+$") and
           (run == compact or run == table.concat({compact:sub(1,8),compact:sub(9,12),compact:sub(13,16),
                                                   compact:sub(17,20),compact:sub(21)},"-")),
           "Invalid startup refusal selection")
    local work = ctx.root
    for _,part in ipairs({".data","validation","verification",run,"1-launch-startup"}) do
        work = path.join(work,part)
        assert(os.isdir(work) and not os.islink(work),"Invalid startup refusal output")
    end
    assert(work == ctx.work_dir,"Displaced startup refusal output")
    local batch = path.directory(work)
    local file = path.join(batch,"plan.json")
    local identity = digest(file)
    local plan = data.read(file)
    assert(plan.schema == 1 and plan.run == run and plan.route == (focused and "test-case" or "startup") and
           plan.offline == true and plan.diagnostic == false and plan.result == "incomplete" and
           not plan.label and not plan.keep and plan.host == ctx.host and plan.target == ctx.target and
           plan.host_arch == ctx.host_arch and plan.target_arch == ctx.target_arch and
           data.is_array(plan.selections) and #plan.selections == 1,"Wrong startup refusal plan")
    local entry = plan.selections[1]
    local id = focused and "leftover-process" or "blank"
    assert(entry.suite == ctx.name and entry.run == run and entry.scope == ctx.scope and entry.selection == 1 and
           entry.result == "unstarted" and data.is_array(entry.observed) and #entry.observed == 0 and
           data.is_array(entry.completed) and #entry.completed == 0 and data.is_array(entry.sources) and
           data.is_array(entry.requested) and #entry.requested == (focused and 1 or 40) and
           #entry.requested == #ctx.cases and ctx.cases[1].id == id,"Wrong startup refusal inventory")
    for i,row in ipairs(ctx.cases) do assert(entry.requested[i] == row.id,"Displaced startup refusal case") end
    local options = inputs(ctx,plan,data,focused)
    local selection,expected = owner_inputs(ctx,owner,pins,entry,focused)
    local function confirm()
        current()
        for _,name in ipairs({"result.json","selection-1.json"}) do
            local result = path.join(batch,name)
            assert(not os.exists(result) and not os.islink(result),"Closed startup refusal run")
        end
        sources.check(options,ctx,entry.sources,"in copied startup fixture")
        sources.check(owner,selection,expected,"in startup refusal owner")
        assert(io.readfile(path.join(ctx.root,provider),{encoding="binary"}) == refusal,
               "Expected the deliberate toolchain refusal")
        assert(digest(file) == identity,"Changed startup refusal inputs")
        current()
    end
    confirm()
    return function(row,dir)
        assert(row.id == id and row.file == "cases/" .. id .. ".json" and dir == path.join(work,id) and
               os.isdir(dir) and not os.islink(dir),"Wrong startup refusal case")
        confirm()
        local denied = import("environment",{rootdir=path.join(ctx.root,"tools/pipeline/domains/build"),
                                            anonymous=true,nocache=true})
        local ok,reason = pcall(denied.resolve,ctx)
        confirm()
        assert(not ok and tostring(reason):find("toolchain refused " .. ctx.name .. "/" .. ctx.scope ..
               " run " .. run,1,true),"Missing deliberate startup refusal")
        raise("%s",tostring(reason))
    end
end
