-- Reject incomplete batches before the first producer. Actual artifact,
-- digest, role, package and platform validation stays with the coordinator.
local data = import("data", {rootdir=os.scriptdir(), anonymous=true})
local options = import("command_options", {rootdir=os.scriptdir(), anonymous=true})

local function present(value)
    return type(value) == "string" and value:match("%S") ~= nil
end

local function strings(value)
    if present(value) then return true end
    if not data.is_array(value) or #value == 0 then return false end
    for _, arg in ipairs(value) do if not present(arg) then return false end end
    return true
end

local function digest(value)
    return present(value) and #value == 64 and value:match("^%x+$") ~= nil
end

local function check(plan, inputs)
    local name = plan.name
    local function require_key(key, test)
        if not (test or present)(inputs[key]) then
            raise("Missing or invalid %s for %s", key, plan.selector or name)
        end
    end
    if name == "discovery" or name == "layout" or name == "verification-contract" then
        for key in pairs(inputs) do raise("Unexpected %s input %s", name, key) end
    elseif name == "launch-startup" then
        if plan.scope == "case" or inputs.Program ~= nil or inputs.Dependencies ~= nil or inputs.Work ~= nil then
            require_key("Program", strings)
            require_key("Dependencies", strings)
            require_key("Work")
        end
    elseif name == "native-abi" and plan.scope == "case" then
        require_key("RunId")
        require_key("ReceiptSha256", digest)
        if plan.cases[1].id:match("^worker%-") then require_key("WorkerLogSha256", digest) end
    elseif name == "launch-trial-rust" and inputs.Role ~= nil then
        require_key("Role")
        local prefix = inputs.Role .. "-"
        if plan.scope == "suite" or plan.cases[1].id:sub(1,#prefix) ~= prefix then
            raise("Trial role differs from selection")
        end
    elseif name == "rendering-foundry" then
        require_key("Blender")
    elseif name == "rendering-frames" then
        local special = {["blank-window"]="BlankValidationDirectory", ["held-frame-pair"]="ControlValidationDirectory"}
        for _, row in ipairs(plan.cases) do
            local key = special[row.id]
            if key and inputs[key] ~= nil then require_key(key) else require_key("ValidationDirectory") end
        end
    elseif name == "rendering-timing" then
        require_key("ManifestPath")
    elseif name == "build-linux-cpu" then
        require_key("Linker")
        require_key("LinkerSha256", digest)
        assert(path.is_absolute(inputs.Linker), "Expected an absolute Linker path")
    end
end

function prepare(ctx, plans)
    for _, plan in ipairs(plans) do
        local input = ctx.inputs[plan.name]
        if input ~= nil and not data.is_object(input) then raise("Invalid inputs for %s", plan.name) end
        check(plan, input or {})
        options.check_suite_tools(ctx, plan, input or {}, plans)
    end
end
