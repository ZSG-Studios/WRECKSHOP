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
    local pair_required = "Expected an absolute Linker and reviewed LinkerSha256 together"
    local tools_refused = "Duplicate or unsupported host tools"
    local function rejected(fn, reason)
        local message
        try {fn, catch {function(err) message = tostring(err) end}}
        assert(message and message:find(reason, 1, true),
               "Expected " .. reason .. ", got " .. (message or "success"))
    end
    for _, command in ipairs({"live-pin-snapshot", "live-pin-verify", "live-project-identity",
                               "live-pin-capture", "live-stage", "live-frames", "live-performance",
                               "live-rendering-review"}) do
        local test = request(command, "linux")
        local evidence = options.launch_inputs(test, pair())
        assert(table.empty(evidence) and test.inputs.Linker == file and test.inputs.LinkerSha256 == digest,
               "Lost native host tools or forwarded tool options as evidence")
        rejected(function() options.launch_inputs(request(command,"linux"), {}) end, pair_required)
        rejected(function() options.launch_inputs(request(command,"windows"), pair()) end, tools_refused)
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
    rejected(function() options.launch_inputs(request("live-frames","linux"), args) end, "Unexpected --sdkroot")
    rejected(function() options.launch_inputs(json,pair()) end, tools_refused)
    rejected(function() options.launch_inputs(request("live-stage","linux"),{linker=file}) end, pair_required)
    rejected(function() options.launch_inputs(request("live-stage","linux"),{["linker-sha256"]=digest}) end, pair_required)
    rejected(function() options.launch_inputs(request("live-stage","linux"),{linker=file,["linker-sha256"]=string.rep("0",64)}) end, "Native linker pin mismatch")
    rejected(function() options.launch_inputs(request("live-stage","linux",{Artifact=file}),pair()) end, "Unexpected host tool input Artifact")
    rejected(function() options.launch_inputs(request("live-stage","windows",{SDKROOT=work}),{}) end, "Unexpected host tool input SDKROOT")
    rejected(function() options.check_live("live-compare",pair(),"review") end, "Unexpected --linker")
    rejected(function() options.check_live("live-session",pair(),"scenario") end, "Missing --connection-hooks for live-session")
    rejected(function() options.unique({"ws","--linker=a","--linker=b","live-frames"}) end, "Repeated --linker")
    rejected(function() options.launch_inputs(request("live-frames","windows",{Git=file}),{}) end, "Unexpected host tool input Git")
    rejected(function() options.launch_inputs(request("live-rendering-review","windows",{Git=file}),{}) end, "Unexpected host tool input Git")
    for _, key in ipairs({"role","mode","target-os","subject","linker","sdkroot","inputs"}) do
        rejected(function() options.value(key, false) end, "Expected a string for " .. key)
        rejected(function() options.value(key, true) end, "Expected a string for " .. key)
    end
    assert(options.value("offline", true) == true and options.value("role", nil) == nil)
    local cross = request("live-performance","linux")
    cross.target = "windows"
    rejected(function() options.launch_inputs(cross,pair()) end, "Launch tools require the native host and target")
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
        rejected(function() api.route(request(command,"linux"), {offline=true}) end, pair_required)
        rejected(function() api.route(request(command,"windows"), flags) end, tools_refused)
    end
    rejected(function() api.route(request("test-live-graph","linux"), pair()) end, "Unexpected --linker")
    rejected(function() api.route(request("layout","windows"), {keep="garbage"}) end, "Expected positive run retention")
    local fixtures = ctx.registry.read(path.join(ctx.root, "tools/tests/suites/launch-fixtures"))
    local selected = ctx.registry.select_cases({fixtures}, {"launch-fixtures/graph-row-order",
                                                            "launch-fixtures/performance-and-h11-rows"})
    local batch = request("test-batch", "linux", {["launch-fixtures"]={Linker=file,LinkerSha256=digest}})
    local inputs = import("core.verification_inputs", {rootdir=path.join(ctx.root,"tools/pipeline"), anonymous=true})
    inputs.prepare(batch, selected)
    rejected(function() inputs.prepare(batch, {selected[1]}) end, "Unexpected tools for a data-only fixture")
    batch.inputs = {}
    inputs.prepare(batch, {selected[1]})
    rejected(function() inputs.prepare(batch, selected) end, pair_required)
end

-- Require the independent digest at the option boundary, then follow each route
-- to its evidence owner. A stale digest is refused before any native build.
local function rendering_review(ctx, options, work)
    local l, command = ctx.layout, "live-rendering-review"
    local digest = string.rep("b", 64)
    local flags = {offline=true, ["review-input"]="binding.json", ["review-input-sha256"]=digest}
    local binding = path.join(work, "rendering-binding.json")
    io.writefile(binding, "{}")
    assert(hash.sha256(binding):lower() ~= digest, "Fixture digest must differ from its binding")
    local live = import("live", {rootdir=path.join(ctx.root, "tools/pipeline/domains/rendering"), anonymous=true})
    for _, kind in ipairs({"full-display", "viewer-display", "h11-public"}) do
        options.check_live(command, flags, kind)
        assert(table.concat(options.argv(flags, kind), " ") ==
               kind .. " --review-input=binding.json --review-input-sha256=" .. digest,
               "Lost the reviewed binding or its digest for " .. kind)
        local request = {root=ctx.root, command=command, work_dir=work, launch_record={}, inputs={},
                         cancelled=function() return false end}
        local failure
        try {function()
            live.run(request, {["review-input"]=binding, ["review-input-sha256"]=digest}, kind)
        end, catch {function(err) failure = tostring(err) end}}
        assert(failure and failure:find("Changed or unavailable " .. kind .. " binding", 1, true),
               failure or "Accepted a stale rendering binding")
        assert(request.launch_record.evidenceSha256 == nil and
               not os.exists(path.join(work, "rendering-" .. kind)), "Refused review produced evidence")
    end
    for _, key in ipairs({"offline", "review-input", "review-input-sha256"}) do
        local changed = {}
        for name, value in pairs(flags) do if name ~= key then changed[name] = value end end
        l.refused(options, command, changed, "h11-public", "Missing --" .. key)
    end
    l.refused(options, command, flags, nil, "Unexpected or missing subject")
    l.refused(options, command, flags, "h11", "Unsupported rendering review")
    local changed = {offline=true, ["review-input"]="binding.json", ["review-input-sha256"]=digest:sub(2)}
    l.refused(options, command, changed, "h11-public", "Expected 64 hexadecimal digits for --review-input-sha256")
    changed["review-input-sha256"], changed.role = digest, "A"
    l.refused(options, command, changed, "h11-public", "Unexpected --role")
end

function check(ctx, row, work_dir)
    local l = ctx.layout
    local options = l.command_options(ctx)
    host_tools(ctx, options, work_dir)
    rendering_review(ctx, options, work_dir)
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
    local publication = "compact-role-publication-sha256"
    for _, route in ipairs({
        {"live-stage", {["guest-sha256"]=digest}, "scenario"},
        {"live-project-identity", {}, "stage"},
        {"live-pin-capture", capture, "stage"},
        {"live-session", {mode="EarlyMovement", ["connection-hooks"]="hooks", ["pins-file"]="pins"}, "scenario"}
    }) do
        local command, ordinary, subject = table.unpack(route)
        options.check_live(command, ordinary, subject)
        local compact = {}
        for key, value in pairs(ordinary) do compact[key] = value end
        compact[publication] = digest
        options.check_live(command, compact, subject)
        local argument = "--" .. publication .. "=" .. digest
        assert(table.concat(options.argv(compact, subject), " "):find(argument, 1, true),
               "Lost explicit compact publication selection for " .. command)
        compact[publication] = digest:sub(2)
        l.refused(options, command, compact, subject, "Expected 64 hexadecimal digits for --" .. publication)
    end
    l.refused(options, "live-pin-verify",
              {commit=verify.commit, ["source-sha256"]=digest, [publication]=digest}, nil,
              "Unexpected --" .. publication)
    l.refused(options, "live-stage", {["guest-sha256"]=digest, ["trial-mode"]="GameplayZero",
              [publication]=digest}, "scenario", "Compact publication requires ordinary EarlyMovement role inputs")
    l.refused(options, "live-session", {mode="Full", ["connection-hooks"]="hooks", ["pins-file"]="pins",
              [publication]=digest}, "scenario", "Compact publication requires ordinary EarlyMovement role inputs")
    local pin_source = "tools/pipeline/domains/launch/pins.lua"
    local pins = l.source(ctx, pin_source)
    for _, name in ipairs({"source_rows", "verify_source", "project_identity", "public_identity"}) do
        l.contains(pins, "function " .. name .. "(", pin_source)
    end
    return true
end
