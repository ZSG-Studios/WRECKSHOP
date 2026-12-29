-- Published trial program paths are always relative to the workspace.
local labels = {GameplayZero = "gameplay%-zero", GameplayImpaired = "gameplay%-impaired"}
local roles = {"client", "server", "worker"}

function route(mode, run, suffix, role_root)
    local label = labels[mode]
    if not label then return nil, "Unknown gameplay trial mode." end
    local stamp = "^%d%d%d%d%-%d%d%-%d%d_%d%d%-%d%d%-%d%d"
    local tail = "%-" .. label .. "$"
    if type(run) ~= "string" or not (run:match(stamp .. tail) or run:match(stamp .. "_%d%d+" .. tail)) then
        return nil, "Gameplay trial run label does not match its mode."
    end
    local root = (role_root or ".data/build/live") .. "/gameplay-trial/"
    return {
        mode = mode, feature = "gameplay-trial", projectSchema = 3, finalOffset = 57,
        programs = {
            client = root .. "client/wreckshop" .. suffix,
            server = root .. "server/wreckshop" .. suffix,
            worker = root .. "server/wreckshop-worker" .. suffix
        },
        mismatchSchema = 4, mismatchClient = root .. "client/wreckshop-client-incompatible" .. suffix
    }
end

function stage_fields(selected)
    return {mode = selected.mode, feature = selected.feature, projectSchema = selected.projectSchema,
            finalOffset = selected.finalOffset}
end

-- Lua can collapse 3.0 and 3e0 to the same numeric value as 3. Check the
-- original spelling in already decoded trial documents, ignoring quoted data.
function integer_tokens(raw)
    local tokens = raw:gsub("\\.", "_"):gsub('"[^"]*"', "")
    return not tokens:find("%d[%.eE]")
end

function check_stage(manifest, selected)
    if not selected then
        if manifest.trial ~= nil then return nil, "A gameplay trial stage requires explicit trial mode." end
        return true
    end
    local observed = manifest.trial
    local mismatch = "Gameplay trial stage identity differs from its selected mode."
    if type(observed) ~= "table" then return nil, mismatch end
    local expected = stage_fields(selected)
    for key, value in pairs(expected) do
        if observed[key] ~= value then return nil, mismatch end
    end
    for key in pairs(observed) do
        if expected[key] == nil then return nil, mismatch end
    end
    if type(manifest.programs) ~= "table" or #manifest.programs ~= #roles then
        return nil, "Unexpected gameplay trial role entries."
    end
    for _, role in ipairs(roles) do
        local count, filename = 0
        for _, entry in ipairs(manifest.programs) do
            if entry.role == role then count, filename = count + 1, entry.workspacePath end
        end
        if count ~= 1 or filename ~= selected.programs[role] then
            return nil, "Gameplay trial " .. role .. " must use its published role path."
        end
    end
    return true
end

local function fixture(spec, suffix)
    local manifest = {programs = {}}
    local original, reason
    if spec.mode then
        original, reason = route(spec.mode, spec.run, suffix)
        if not original then return nil, reason end
        manifest.trial = stage_fields(original)
        for i, role in ipairs(roles) do
            manifest.programs[i] = {role = role, workspacePath = original.programs[role]}
        end
    end
    local selected = original
    if spec.ordinary then selected = nil end
    if spec.selection then
        selected = assert(route(spec.selection.mode, spec.selection.run, suffix))
    end
    if spec.replace then
        local replace = spec.replace
        if replace.copy then
            manifest.programs[replace.index] = manifest.programs[replace.copy]
        else
            manifest.programs[replace.index].workspacePath = replace.path .. suffix
        end
    end
    for key, value in pairs(spec.fields or {}) do manifest.trial[key] = value end
    local json = import("core.base.json", {anonymous = true})
    local ok, failure = check_stage(json.decode(json.encode(manifest)), selected)
    if not ok then return nil, failure end
    return selected or "ordinary"
end

function check(ctx, row, spec, case_dir)
    local platform = import("tools.pipeline.core.platform", {rootdir = ctx.root, anonymous = true})
    local suffix = platform.resolve(ctx.root, ctx.host, ctx.target, ctx.host_arch, ctx.target_arch).target_exe_suffix
    if row.id == "separate-mismatch" then
        local opts = {rootdir=ctx.root,anonymous=true}
        assert(integer_tokens('{"projectSchema":3,"finalOffset":57,"version":"3.0"}') and
               not integer_tokens('{"projectSchema":3.0}') and not integer_tokens('{"finalOffset":57e0}'),
               "Trial fields require exact integer tokens")
        local checks = import("tools.pipeline.domains.launch.trial_release_checks",opts)
        checks.check(ctx,spec,case_dir,suffix,{route=route})
    end
    local result, failure = fixture(spec, suffix)
    if spec.refuse then
        assert(not result and failure == spec.refuse, "Expected " .. spec.refuse .. " Observed " .. tostring(failure))
    elseif spec.expect == "ordinary" then
        assert(result == "ordinary", failure or "Expected an ordinary stage")
    else
        assert(type(result) == "table", failure or "Expected a selected trial route")
        for key, value in pairs(spec.expect) do
            if key == "mismatchClient" then value = value .. suffix end
            assert(result[key] == value, "Unexpected trial route field " .. key)
        end
        for _, role in ipairs(roles) do
            assert(result.programs[role] ~= result.mismatchClient, "Mismatch role leaked into collection")
        end
    end
    return true
end
