local function host_tools(ctx, options, work)
    -- Exercise only the option boundary. No compiler or session is started.
    local file = path.join(work, "driver-input")
    io.writefile(file, "local pin fixture")
    local digest = hash.sha256(file):upper()
    local function request(command, host, inputs)
        return {root=ctx.root, command=command, host=host, target=host, inputs=inputs or {},
                host_arch="fixture", target_arch="fixture", can_execute=true}
    end
    local function pair()
        return {linker=file, ["linker-sha256"]=digest:lower()}
    end
    local function rejected(fn)
        local caught = false
        try {fn, catch {function() caught = true end}}
        assert(caught, "Accepted invalid or mixed host inputs")
    end
    for _, command in ipairs({"live-pin-snapshot", "live-pin-verify", "live-project-identity",
                               "live-pin-capture", "live-stage", "live-frames", "live-performance"}) do
        local test = request(command, "linux")
        local evidence = options.launch_inputs(test, pair())
        assert(table.empty(evidence) and test.inputs.Linker == file and test.inputs.LinkerSha256 == digest,
               "Lost native host tools or forwarded tool options as evidence")
        rejected(function() options.launch_inputs(request(command,"linux"), {}) end)
        rejected(function() options.launch_inputs(request(command,"windows"), pair()) end)
    end
    local mac = request("live-frames","macos")
    local args = pair()
    args.sdkroot, args.role = work, "A"
    local evidence = options.launch_inputs(mac,args)
    assert(mac.inputs.SDKROOT == work and mac.inputs.Linker == file and evidence.role == "A")
    options.check_live("live-frames",evidence,"source")
    assert(table.concat(options.argv(evidence,"source")," ") == "source --role=A")
    local json = request("live-pin-snapshot","macos", {Linker=file,LinkerSha256=digest,SDKROOT=work})
    local flags = options.launch_inputs(json,{inputs="approved.json"})
    assert(table.empty(flags) and json.inputs.SDKROOT == work and json.inputs.Linker == file)
    options.check_live("live-pin-snapshot", flags)
    assert(#options.argv(flags) == 0)
    rejected(function() options.launch_inputs(request("live-frames","linux"), args) end)
    rejected(function() options.launch_inputs(json,pair()) end)
    rejected(function() options.launch_inputs(request("live-stage","linux"),{linker=file}) end)
    rejected(function() options.launch_inputs(request("live-stage","linux"),{["linker-sha256"]=digest}) end)
    rejected(function() options.launch_inputs(request("live-stage","linux"),{linker=file,["linker-sha256"]=string.rep("0",64)}) end)
    rejected(function() options.launch_inputs(request("live-stage","linux",{Artifact=file}),pair()) end)
    rejected(function() options.launch_inputs(request("live-stage","windows",{SDKROOT=work}),{}) end)
    rejected(function() options.check_live("live-compare",pair(),"review") end)
    rejected(function() options.check_live("live-session",pair(),"scenario") end)
    rejected(function() options.unique({"ws","--linker=a","--linker=b","live-frames"}) end)
    rejected(function() options.launch_inputs(request("live-frames","windows",{Git=file}),{}) end)
    for _, key in ipairs({"role","mode","target-os","subject","linker","sdkroot","inputs"}) do
        rejected(function() options.value(key, false) end)
        rejected(function() options.value(key, true) end)
    end
    assert(options.value("offline", true) == true and options.value("role", nil) == nil)
    local cross = request("live-performance","linux")
    cross.target = "windows"
    rejected(function() options.launch_inputs(cross,pair()) end)
    local api = import("core.commands", {rootdir=path.join(ctx.root,"tools/pipeline"), anonymous=true})
    for command, names in pairs({
        ["test-live-fixtures"]={"launch-fixtures"}, ["test-live-observations"]={"rendering-display"},
        ["test-live-performance"]={"rendering-performance","rendering-physics"},
        ["test-live-simulator"]={"gameplay-simulator"}, ["test-live-rejoin"]={"gameplay-rejoin"},
        ["test-live-replacement"]={"gameplay-replacement"}
    }) do
        local fixture, flags = request(command,"macos"), pair()
        flags.sdkroot, flags.offline = work, true
        api.route(fixture, flags)
        for _, name in ipairs(names) do
            local tools = assert(fixture.inputs[name], "Missing native tools for " .. name)
            assert(tools.Linker == file and tools.LinkerSha256 == digest and tools.SDKROOT == work)
            fixture.inputs[name] = nil
        end
        assert(table.empty(fixture.inputs), "Unrelated producer received tool inputs")
        rejected(function() api.route(request(command,"linux"), {offline=true}) end)
        rejected(function() api.route(request(command,"windows"), flags) end)
    end
    rejected(function() api.route(request("test-live-graph","linux"), pair()) end)
    rejected(function() api.route(request("layout","windows"), {keep="garbage"}) end)
    local fixtures = ctx.registry.read(path.join(ctx.root, "tools/tests/suites/launch-fixtures"))
    local selected = ctx.registry.select_cases({fixtures}, {"launch-fixtures/graph-row-order",
                                                            "launch-fixtures/performance-and-h11-rows"})
    local batch = request("test-batch", "linux", {["launch-fixtures"]={Linker=file,LinkerSha256=digest}})
    local inputs = import("core.verification_inputs", {rootdir=path.join(ctx.root,"tools/pipeline"), anonymous=true})
    inputs.prepare(batch, selected)
    rejected(function() inputs.prepare(batch, {selected[1]}) end)
    batch.inputs = {}
    inputs.prepare(batch, {selected[1]})
    rejected(function() inputs.prepare(batch, selected) end)
end

function check(ctx, row, work_dir)
    local l = ctx.layout
    local options = l.command_options(ctx)
    host_tools(ctx, options, work_dir)
    local digest = string.rep("B", 64)
    options.check_live("live-pin-snapshot", {}, nil)
    l.refused(options, "live-pin-snapshot", {}, "stage", "Unexpected or missing subject")
    local verify = {commit=string.rep("1", 40), ["source-sha256"]=digest}
    options.check_live("live-pin-verify", verify, nil)
    l.refused(options, "live-pin-verify", {commit=verify.commit}, nil, "Missing --source-sha256")
    options.check_live("live-project-identity", {}, "stage")
    l.refused(options, "live-project-identity", {}, nil, "Unexpected or missing subject")
    local capture = {commit=verify.commit, ["source-sha256"]=digest, ["scenario-file"]="scenario",
                     ["connection-hooks"]="hooks", ["hook-sha256"]=digest, ["protocol-sha256"]=digest}
    options.check_live("live-pin-capture", capture, "stage")
    for key in pairs(capture) do
        local changed = {}
        for name, value in pairs(capture) do if name ~= key then changed[name] = value end end
        l.refused(options, "live-pin-capture", changed, "stage", "Missing --" .. key)
    end
    l.refused(options, "live-pin-capture", capture, nil, "Unexpected or missing subject")
    local pin_source = "tools/pipeline/domains/launch/pins.lua"
    local pins = l.source(ctx, pin_source)
    for _, name in ipairs({"source_rows", "verify_source", "project_identity", "public_identity"}) do
        l.contains(pins, "function " .. name .. "(", pin_source)
    end
    if os.isfile(path.join(ctx.root, "tools/wreckshop.ps1")) then
        l.pattern(l.source(ctx, "tools/wreckshop.ps1"), "%$Command%s+%-eq%s+'live%-normalize'", "tools/wreckshop.ps1")
    end
    return true
end
