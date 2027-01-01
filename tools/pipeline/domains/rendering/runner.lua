-- Suite evidence and reviewed compiler inputs share the caller's JSON object.
-- Live/public readers supply evidence through explicit arguments instead.
local function evidence_keys(ctx, suite, inputs)
    if suite == "rendering-timing" then return {ManifestPath=true} end
    if suite ~= "rendering-frames" then return {} end
    local special = {["blank-window"]="BlankValidationDirectory", ["held-frame-pair"]="ControlValidationDirectory"}
    local fields = {Role=false} -- optional, checked against the selected role by the analyzer
    for _, row in ipairs(ctx.cases) do
        local key = special[row.id]
        if not key or inputs[key] == nil then key = "ValidationDirectory" end
        fields[key] = true
    end
    return fields
end

local function split_inputs(ctx, suite)
    local data = import("tools.pipeline.core.data", {rootdir=ctx.root, anonymous=true})
    local build = import("tools.pipeline.domains.build.lifecycle_bridge", {rootdir=ctx.root, anonymous=true})
    local inputs = ctx.inputs
    if inputs == nil then inputs = {} end
    local label = suite or ctx.command or "rendering review"
    assert(data.is_object(inputs), label .. " requires named inputs")
    local allowed = evidence_keys(ctx, suite, inputs)
    local tools, evidence = {}, {}
    for key, value in pairs(inputs) do
        assert(type(value) == "string" and value:match("%S") and not value:find("%z"),
               label .. " invalid input " .. key)
        if allowed[key] ~= nil then
            evidence[key] = value
        elseif (key == "Linker" or key == "LinkerSha256" or key == "SDKROOT")
            and build.platform_input(ctx, key, value) then
            tools[key] = value
        else
            raise("%s unexpected or invalid input %s", label, key)
        end
    end
    for key, required in pairs(allowed) do
        assert(not required or evidence[key], label .. " requires " .. key)
    end
    -- Build also requires the pair on hosts with an external linker and
    -- checks the file digest and optional SDK directory before compilation.
    assert(table.empty(tools) or (tools.Linker and tools.LinkerSha256),
           label .. " requires Linker and LinkerSha256 together")
    return tools, evidence
end

-- Resolve the actual host toolchain before writing a request or generating fixtures.
local function prepare(ctx, tools)
    assert(not ctx.cancelled(), "Cancelled before rendering host preparation")
    local api = {rootdir = path.join(ctx.root, "tools/pipeline/core"), anonymous = true}
    local build = import("build", api)
    local platform = import("platform", api)
    local host = {}
    for key, value in pairs(ctx) do host[key] = value end
    host.inputs, host.args = tools, {}
    host.target, host.target_arch = ctx.host, ctx.host_arch
    local system = platform.resolve(ctx.root, host.host, host.target, host.host_arch, host.target_arch)
    assert(system.can_execute, "Missing native analyzer host")
    local env = build.env(host)
    return {host=host, build=build, system=system, triple=assert(env.target_triple, "Missing host compiler target")}
end

local function compile(ctx, work, prepared)
    local host, build, system, triple = prepared.host, prepared.build, prepared.system, prepared.triple
    local json = import("core.base.json", {anonymous = true})
    local domain = path.join(ctx.root, "tools/pipeline/domains/rendering")
    local manifest = path.join(domain, "native", "Cargo.toml")
    local target = path.join(ctx.root, ".data", "build", "pipeline", "rendering", host.host, host.host_arch)
    if ctx.slot then
        local fixtures = import("tools.pipeline.domains.launch.fixtures", {rootdir=ctx.root, anonymous=true})
        local producer = fixtures.isolated_producer_root(ctx)
        assert(work == path.join(producer, "rendering") and os.isdir(work) and not os.islink(work),
               "Wrong isolated rendering work directory")
        assert(type(ctx.fixture_native_target) == "function", "Missing active rendering target binding")
        target = ctx.fixture_native_target()
        assert(type(target) == "string" and not os.exists(target) and not os.islink(target),
               "Missing, existing or linked isolated rendering target")
    end
    local args = {"build", "--offline", "--locked", "--manifest-path", manifest, "--target-dir", target,
                  "--target", triple, "--message-format=json", "--bin", "wreckshop-rendering"}
    assert(not ctx.cancelled(), "Cancelled before native rendering preparation")
    local output, diagnostics = build.cargo(host, args, {curdir = ctx.root})
    io.writefile(path.join(work, "compiler.jsonl"), output, {encoding = "binary"})
    io.writefile(path.join(work, "compiler.stderr"), diagnostics, {encoding = "binary"})
    local exe
    for line in output:gmatch("[^\r\n]+") do
        local artifact = json.decode(line)
        if artifact.reason == "compiler-artifact" and artifact.target.name == "wreckshop-rendering" then
            assert(not exe and type(artifact.executable) == "string", "Ambiguous rendering analyzer")
            exe = artifact.executable
        end
    end
    local name = "wreckshop-rendering" .. system.exe_suffix
    local expected = path.join(target, triple, "debug", name)
    assert(exe and path.normalize(exe) == path.normalize(expected) and os.isfile(exe) and not os.islink(exe),
           "Cargo supplied no matching rendering analyzer")
    local pin = hash.sha256(exe)
    local isolated = path.join(work, name)
    assert(not os.exists(isolated) and not os.islink(isolated), "Existing analyzer output")
    os.cp(exe, isolated)
    assert(os.isexec(isolated) and hash.sha256(isolated) == pin, "Changed rendering analyzer")
    json.savefile(path.join(work, "compiler.json"), {target = triple, executableSha256 = pin:upper(),
        manifestSha256 = hash.sha256(manifest):upper(), lockSha256 = hash.sha256(path.join(domain, "native/Cargo.lock")):upper()})
    return isolated
end

function analyzer(ctx, work)
    local tools = split_inputs(ctx)
    return compile(ctx, work, prepare(ctx, tools))
end

-- Bind readiness to the same authored plan and script bytes as Gameplay.
-- Reuse one immutable input per suite. Each observation still owns its output.
local function display_input(ctx, cases, work, data)
    if ctx.name ~= "rendering-display" then return end
    local required = false
    for _, row in ipairs(cases) do
        if row.id:match("^readiness%-") or row.id:match("^retry%-") or
           row.id == "standalone-clock" or row.id == "closed-split-binding" then required = true end
    end
    if not required then return end
    local plan = path.join(ctx.root, "tools/pipeline/domains/gameplay/plan")
    local pins = {}
    for _, name in ipairs({"materialize.lua", "stock.json", "display.json", "pins.json", "receipt.json",
                           "annotation.json", "../compare/checkpoints.json"}) do
        local file = path.join(plan, name)
        assert(os.isfile(file) and not os.islink(file), "Missing authored display source " .. name)
        pins[name] = hash.sha256(file):upper()
    end
    local materialize = import("materialize", {rootdir = plan, anonymous = true, nocache = true})
    local stock, display, receipt = materialize.load_inputs(plan)
    local folder = path.join(work, "scenario-inputs")
    os.mkdir(folder)
    local original, schedule = materialize.materialize(stock, display, 4000, receipt, folder)
    assert(original and schedule and #original.Steps == 46 and #schedule.Requests == 3,
           "Missing original Full display fixture")
    local file = path.join(work, "display-input.json")
    data.write(file, {original=original, schedule=schedule, sources=pins})
    local function check()
        for name, digest in pairs(pins) do
            assert(hash.sha256(path.join(plan, name)):upper() == digest, "Authored display source changed " .. name)
        end
    end
    check()
    return hash.sha256(file):upper(), check
end

function run(ctx)
    local json = import("core.base.json", {anonymous = true})
    local process = import("core.base.process", {anonymous = true})
    local data = import("data", {rootdir = path.join(ctx.root, "tools/pipeline/core"), anonymous = true})
    local tools, evidence = split_inputs(ctx, ctx.name)
    local work = path.join(ctx.work_dir, "rendering")
    assert(#ctx.cases > 0 and not os.exists(work) and not os.islink(work), ctx.name .. " needs a fresh output directory")
    os.mkdir(work)
    local cases, sources, pins, native = {}, {}, {}, {}
    for _, row in ipairs(ctx.cases) do
        local tag = ctx.name .. "/" .. row.id .. " [" .. row.file .. "]"
        assert(not ctx.cancelled(), tag .. " cancelled")
        local declaration = path.join(ctx.suite_dir, row.file)
        pins[row.id] = hash.sha256(declaration):upper()
        local case = data.read(declaration)
        assert(case.id == row.id and type(case.source) == "string" and os.isfile(path.join(ctx.root, case.source)),
               tag .. " native source differs or is missing")
        native[row.id] = case.source
        sources[row.id] = tag .. " " .. case.source
        table.insert(cases, {id = row.id, file = row.file})
    end
    local prepared = prepare(ctx, tools)
    local request = {suite = ctx.name, scope = ctx.scope, cases = cases, pins = pins,
                     host = ctx.host, target = ctx.target, host_arch = ctx.host_arch, target_arch = ctx.target_arch}
    if not table.empty(evidence) then request.inputs = evidence end
    local check_display
    request.displaySha256, check_display = display_input(ctx, cases, work, data)
    json.savefile(path.join(work, "request.json"), request)
    local request_pin = hash.sha256(path.join(work, "request.json")):upper()
    local exe = compile(ctx, work, prepared)
    if check_display then check_display() end
    assert(not ctx.cancelled(), ctx.name .. " cancelled after Cargo")
    local build = import("tools.pipeline.domains.build.process", {rootdir = ctx.root, anonymous = true})
    local proc = process.openv(exe, {work, request_pin}, {curdir = ctx.root})
    local function wait(timeout)
        return build.guarded(ctx.host, function() return proc:wait(timeout) end)
    end
    local function close()
        build.guarded(ctx.host, function() return proc:close() end)
    end
    local result = {suite = ctx.name, scope = ctx.scope, result = "pass", cases = {}}
    local function abort(reason)
        io.writefile(path.join(work, "cancel"), "cancel")
        -- Never terminate an admitted native write. Its receipt is retained and
        -- the cancel marker also stops admission of every later selection.
        wait(-1)
        close()
        raise("%s", reason)
    end
    for _, row in ipairs(cases) do
        local tag = sources[row.id]
        local folder = path.join(work, row.id)
        if ctx.cancelled() then abort(tag .. " cancelled") end
        -- The analyzer waits for this individual admission, even within a full suite.
        io.writefile(path.join(work, row.id .. ".start"), row.id)
        while not os.isfile(path.join(folder, "done")) do
            local exited, status = wait(20)
            if exited ~= 0 then
                close()
                if not os.isfile(path.join(folder, "done")) then
                    raise("%s interrupted (exit %s), inspect %s", tag, tostring(status), folder)
                end
                proc = nil
                if status ~= 0 or row ~= cases[#cases] then
                    local partial = json.loadfile(path.join(folder, "result.json"))
                    raise("%s failed (%s), inspect %s", tag, tostring(partial.error or status), folder)
                end
                break
            end
            if ctx.cancelled() then abort(tag .. " cancelled") end
        end
        local receipt = json.loadfile(path.join(folder, "result.json"))
        if receipt.suite ~= ctx.name or receipt.scope ~= ctx.scope or receipt.id ~= row.id or
           receipt.file ~= row.file or receipt.source ~= native[row.id] or receipt.caseSha256 ~= pins[row.id] or
           receipt.result ~= "pass" or not data.is_object(receipt.evidence) then
            local reason = tag .. " " .. tostring(receipt.error or "incomplete evidence") .. " " .. folder
            if proc then abort(reason) end
            raise("%s", reason)
        end
        if ctx.on_case then ctx.on_case(row) end
        table.insert(result.cases, {id = row.id, file = row.file, result = "pass"})
    end
    if proc then
        local exited, status = wait(-1)
        close()
        assert(exited == 1 and status == 0, ctx.name .. " native analyzer failed after its last receipt")
    end
    if check_display then check_display() end
    assert(not ctx.cancelled(), ctx.name .. " cancelled before publication")
    return result
end
