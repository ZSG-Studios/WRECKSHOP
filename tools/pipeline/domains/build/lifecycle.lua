local json = import("core.base.json")
local cases = {"template-filenames",
               "malformed-recovery",
               "reserved-labels",
               "disjoint-allocations",
               "last-consumer",
               "caller-module-path",
               "early-setup-failure",
               "interrupted-recovery",
               "preview-retention",
               "linked-exclusions",
               "metadata-inventory",
               "capacity-budget",
               "retained-failure",
               "concurrent-duplicate",
               "hardlink-order",
               "admission-recheck"}

local function helper(ctx)
    return import("tools.pipeline.domains.build.lifecycle_bridge", {rootdir = ctx.root})
end

local function xmake_directory(ctx)
    return helper(ctx).reference_pin(ctx,"packages").xmake.Directory
end

local function digest(value, label)
    assert(type(value) == "string" and #value == 64 and value:match("^[A-F0-9]+$"), "missing or malformed " .. label)
    return value
end

function run(ctx)
    local inputs = ctx.inputs or {}
    local action = ({["init-slot"]="init", ["recover-slot"]="recover", ["complete-slot"]="complete",
                     ["slot-consumer"]="consume"})[ctx.command] or inputs.action or ctx.subject
    assert(not ctx.subject or ctx.subject == action, "conflicting slot actions")
    local name = inputs.slot
    assert(type(name) == "string" and #name <= 24 and name:match("^[a-z][a-z0-9%-]*$") and
        not name:find("--",1,true) and name:sub(-1) ~= "-" and name ~= "admission" and name ~= "lifecycle",
        "invalid or reserved validation slot label")
    local native = helper(ctx)
    local request = {action=action, slot=name, xmake_directory=native.slot_directory(ctx)}
    if action == "init" then
        local phase = inputs.phase
        assert(phase == "empty" or phase == "cache-only" or phase == "missing-archive", "invalid phase")
        local peak, floor = inputs.peak, inputs.floor
        assert(type(peak)=="number" and type(floor)=="number" and peak > 0 and floor >= 0 and
            peak == math.floor(peak) and floor == math.floor(floor) and peak <= 9007199254740991 and floor <= 9007199254740991,
            "provide exact peak and floor bytes")
        request.ticket = {slot=name, job=assert(inputs.job), phase=phase, peak=peak, floor=floor,
                          scopeSha=digest(inputs.scopeSha, "scope SHA")}
    elseif action == "recover" or action == "complete" then
        request.scopeSha = digest(inputs.scopeSha, "scope SHA")
        if action == "complete" then request.planSha = digest(inputs.planSha, "plan SHA") end
    elseif action == "consume" then
        assert(inputs.last == nil or type(inputs.last) == "boolean", "last must be a boolean")
        assert(ctx.slot_driver and ctx.slot_driver.isolated == true and ctx.slot_driver.task == "ws-slot",
            "selected consumer requires the registered slot provider")
        request.task, request.offline = ctx.slot_driver.task, true
        request.argv, request.job, request.last = inputs.argv, assert(inputs.job), inputs.last == true
        assert(type(request.argv) == "table" and #request.argv > 0, "selected consumer needs arguments")
    else
        raise("unsupported validation lifecycle action")
    end
    local command
    if request.argv then
        local _,selected = import("tools.pipeline.core.slot",{rootdir=ctx.root,anonymous=true}).arguments(request.argv)
        command = selected
    end
    local reviewed
    if action == "init" or action == "consume" then
        reviewed = native.admission(ctx,request,command)
        ctx.lifecycle_tools = reviewed
    end
    local tool = native.prepare(ctx)
    if action == "consume" or reviewed then
        native.driver(ctx,request,tool,reviewed)
    end
    local record = native.invoke(ctx, tool, "slot", request)
    print("%s", json.encode(record))
    if record.exit and record.exit ~= 0 then raise("validation consumer failed with exit %d", record.exit) end
    return record
end

-- core.slot validates the active lease and canonical option set. core.build
-- resolves the flags on that same context before handing it to this provider.
function run_slot(ctx)
    local driver = import("tools.pipeline.domains.build.slot_driver", {rootdir=ctx.root, anonymous=true})
    return driver.run(ctx)
end

local function portable_admission(ctx)
    for host,arch in pairs({linux="x86_64",macos="aarch64"}) do
        local backend = import("tools.pipeline.backends."..host..".build",{rootdir=ctx.root,anonymous=true})
        assert(backend.slot_supported(arch) and backend.slot_supported(arch,"setup") and
               backend.slot_supported(arch,"doctor") and type(backend.slot_review) == "function",
               "missing reviewed installation provider for "..host)
        assert(not backend.slot_supported(arch == "aarch64" and "x86_64" or "aarch64","setup"),"wrong slot architecture")
        for _,command in ipairs({"build","test","layout","check","check-addon","startup","catalog","unknown"}) do
            assert(not backend.slot_supported(arch,command),"unexpected selected Unix command "..command)
        end
    end
end

function verify(ctx)
    local native = helper(ctx)
    for key, value in pairs(ctx.inputs or {}) do
        assert(native.platform_input(ctx,key,value), "validation lifecycle uses only isolated fixtures")
    end
    return native.cases(ctx, cases, function(tool, id, spec, work)
        spec.work = work
        spec.xmake_directory = xmake_directory(ctx)
        if id == "admission-recheck" then portable_admission(ctx) end
        local caller = {}
        if id == "caller-module-path" then
            for _, key in ipairs({"PATH","XMAKE_GLOBALDIR","XMAKE_CONFIGDIR","LUA_PATH","LUA_CPATH","PSModulePath"}) do
                caller[key] = os.getenv(key) or false
            end
        end
        local result = native.invoke(ctx, tool, "slot-case", spec)
        for key, value in pairs(caller) do
            assert((os.getenv(key) or false) == value, "caller environment changed: " .. key)
        end
        return result
    end)
end
