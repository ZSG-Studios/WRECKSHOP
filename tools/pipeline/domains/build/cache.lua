local function module(ctx,name)
    return import("tools.pipeline.domains."..name,{rootdir=ctx.root,anonymous=true})
end

local function rejected(action,field)
    local message
    try {action,catch {function(err) message=tostring(err) end}}
    assert(message and message:find("Receipt lacks a required field: build."..field,1,true),"unexpected result for missing "..field)
end

local function runtime(ctx,spec,dir)
    local keys = module(ctx,"build.freshness")
    local function put(relative)
        local file = path.join(dir,relative)
        os.mkdir(path.directory(file))
        io.writefile(file,"control")
    end
    for _,profile in ipairs({"luau","dotnet"}) do
        for _,input in ipairs(keys.runtime_inputs(ctx.host,profile)) do
            if input == ".cargo" or input == "tools/addons/dotnet/pack" or input:match("^sdk/runtimes/") then
                local name = input == ".cargo" and "config.toml" or input == "tools/addons/dotnet/pack" and "Cargo.toml" or "adapter.cpp"
                put(input.."/"..name)
            else put(input) end
        end
    end
    local function vm() return keys.runtime(ctx,dir,"luau",{wasi="fixture"}) end
    local function managed(pin) return keys.runtime(ctx,dir,"dotnet",{rust=pin or "control"}) end
    local before,net = vm(),managed()
    if spec.rename then
        assert(spec.rename == "adapter.cpp.old" and spec.source == "sdk/runtimes/luau/adapter.cpp","invalid rename")
        local file = path.join(dir,spec.source)
        os.mv(file,file..".old")
        assert(before ~= vm() and net == managed(),"filename must invalidate only the Luau reactor")
        os.mv(file..".old",file)
    else
        assert(spec.pin == "rust" and #spec.inputs == 4 and net ~= managed("other"),"missing Rust toolchain input")
        for _,name in ipairs(spec.inputs) do
            local file = path.join(dir,name)
            assert(io.readfile(file) == "control","unexpected source")
            io.writefile(file,"replacement")
            assert(before == vm() and net ~= managed(),"managed cache ignored " .. name)
            io.writefile(file,"control")
            assert(net == managed(),"restored managed input stayed stale")
        end
    end
    assert(before == vm() and net == managed(),"runtime cache did not recover")
end

local function guest(ctx,spec,dir)
    local evidence = module(ctx,"verification.discovery.evidence")
    local keys = module(ctx,"build.freshness")
    local inventory = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true}).read(path.join(ctx.root,"tools/tests/expected.json"))
    local item
    for _,row in ipairs(inventory.Packages) do if row.Id == "movement-rust" then item=row end end
    local receipt = {addon=item.Id,inputRecordSha256=evidence.record(inventory,item.Id),inputPaths=keys.guest_inputs(ctx,item)}
    for _,name in ipairs(spec.inputs or {"addons/rust/movement/addon.toml"}) do
        assert(os.isfile(path.join(ctx.root,name)) and name:match("^[%w_./%-]+$") and not name:find("..",1,true),"unknown input")
        local file = path.join(dir,name)
        os.mkdir(path.directory(file))
        io.writefile(file,"control")
    end
    for _,name in ipairs(receipt.inputPaths) do
        local file = path.join(dir,name)
        if not os.exists(file) then os.mkdir(path.directory(file)); io.writefile(file,"control") end
    end
    receipt.inputs = evidence.snapshot(dir,receipt.inputPaths)
    local function state() return keys.state(ctx,dir,receipt,inventory) end
    assert(state() == "current","control starts stale")
    if spec.controls then
        local cases
        for _,row in ipairs(inventory.Suites) do if row.Id == "worker-abi" then cases=row.Cases end end
        assert(#spec.controls == 2,"missing order control")
        for _,control in ipairs(spec.controls) do
            local a,b
            for i,id in ipairs(cases) do if id==control[1] then a=i elseif id==control[2] then b=i end end
            assert(a and b,"missing frozen worker case")
            cases[a],cases[b] = cases[b],cases[a]
            assert(state() == control[3],"unexpected wire freshness")
            cases[a],cases[b] = cases[b],cases[a]
        end
    else
        assert(#spec.inputs == 5,"missing guest dependency control")
        for _,name in ipairs(spec.inputs) do
            assert(receipt.inputs[name],"missing worker input "..name)
            io.writefile(path.join(dir,name),"changed")
            assert(state() == "stale: "..name,"guest remained current after "..name)
            io.writefile(path.join(dir,name),"control")
        end
    end
    assert(state() == "current","restored guest stayed stale")
end

local function check(ctx,row,spec,dir)
    assert(spec.schema == 1 and spec.id == row.id and os.isfile(path.join(ctx.root,spec.source)),"wrong cache source")
    local workspace = module(ctx,"build.workspace")
    if row.id == "workspace-packer" then
        local entry = {build={}}
        local value = ("AB"):rep(32)
        workspace.products(ctx,entry,function() return value end)
        assert(entry.build.artifacts[spec.required] == value,"packer missing from workspace output")
        rejected(function()
            workspace.products(ctx,entry,function(name) if name ~= spec.required then return value end end)
        end,"artifacts")
        assert(entry.build.artifacts[spec.required] == "missing: not built","missing packer was discarded")
    elseif row.id == "steam-catalog" then
        for i=1,2 do
            local args,catalog,features = workspace.arguments(true,i==2)
            assert(features == (i==2 and "default,steam" or "default"),"wrong workspace features")
            assert((table.concat(args," "):find("wreckshop/steam",1,true) ~= nil) == (i==2),"Steam propagation differs")
            assert(table.concat(catalog," ") == spec.commands[i],"catalog flags crossed Cargo separator")
        end
    elseif row.id == "guest-tool-failure" then
        local guest,proof = module(ctx,"build.guest_tools"),module(ctx,"build.proof")
        local task = {root=path.join(dir,"checkout"),work_dir=path.join(dir,"work")}
        guest.managed_selection(task)
        io.writefile(path.join(dir,"global.json"),"{}")
        local refused
        try {
            function() guest.managed_selection(task) end,
            catch {function(err) refused=tostring(err):find("External SDK selection",1,true) end}
        }
        assert(refused,"managed cache accepted a caller-selected SDK")
        assert(#spec.controls == 2,"missing tool failure control")
        for _,case in ipairs(spec.controls) do
            local entry = {build={compiler="stub",linker="stub"}}
            local export = path.join(dir,case.language..".wasm")
            io.writefile(export,"prior")
            rejected(function()
                guest.build(proof,entry,function()
                    entry.build[case.required]="missing: stub has no tool"
                    return true
                end,function() io.writefile(export,"replacement") end)
            end,case.required)
            assert(io.readfile(export)=="prior" and entry.build[case.required]=="missing: stub has no tool","tool failure changed guest")
        end
    elseif row.id == "runtime-rename" or row.id == "managed-packer-inputs" then runtime(ctx,spec,dir)
    elseif row.id == "index-only-diff" then
        local evidence = module(ctx,"build.freshness")
        local root = path.join(dir,"repository")
        local profile = table.copy(ctx)
        profile.command = "doctor"
        local e = module(ctx,"build.environment").resolve(profile)
        local function git(...)
            return e.invoke(e,e.git,{"-C",root,"-c","core.autocrlf=false","-c","user.name=control",
                "-c","user.email=control@example.invalid","-c","core.hooksPath="..path.join(dir,"no-hooks"),...})
        end
        local function diff() return evidence.diff(e,root) end
        local function stage()
            git("add","--",spec.item)
        end
        assert(spec.item == "control.txt","wrong Git fixture")
        os.mkdir(root)
        git("init","-q")
        io.writefile(path.join(root,spec.item),"control")
        stage()
        git("commit","-q","-m","control")
        local clean = diff()
        local file = path.join(root,spec.item)
        local content = io.readfile(file,{encoding="binary"})
        io.writefile(file,"index only")
        stage()
        io.writefile(file,content,{encoding="binary"})
        assert(clean ~= diff(),"staged-only change was ignored")
        stage()
        assert(clean == diff(),"restored index stayed stale")
    elseif row.id == "guest-wire-order" or row.id == "guest-abi-inputs" then guest(ctx,spec,dir)
    else raise("unknown cache case %s",row.id) end
    return true
end

function verify(ctx)
    assert(table.empty(ctx.inputs) and #ctx.cases == (ctx.scope=="suite" and 8 or 1),"unexpected cache selection")
    return module(ctx,"build.suite").run(ctx,check)
end
