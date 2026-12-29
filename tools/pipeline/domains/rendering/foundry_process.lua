-- Native argv only. Separate profiles let the checkout and the installed ZIP
-- exercise their own operator without touching the caller's Blender settings.
function profile(directory)
    os.mkdir(directory)
    local root = path.join(directory, "blender-user")
    local env = {BLENDER_USER_RESOURCES = root, PYTHONDONTWRITEBYTECODE = "1"}
    for _, name in ipairs({"CONFIG", "EXTENSIONS", "SCRIPTS", "DATAFILES"}) do
        env["BLENDER_USER_" .. name] = path.join(root, name:lower())
    end
    return env
end

function python(ctx, blender)
    local backend = import("rendering", {
        rootdir = path.join(ctx.root, "tools", "pipeline", "backends", ctx.host),
        anonymous = true
    })
    local directory, pattern = backend.foundry_python(blender)
    local found
    for _, file in ipairs(os.files(path.join(directory, "python*"))) do
        if path.filename(file):match(pattern) and os.isexec(file) then
            assert(not found, "Ambiguous bundled Python in " .. directory)
            found = file
        end
    end
    assert(found, "Missing Blender 5.3 bundled Python in " .. directory)
    return found
end

-- Native stdout is retained even on a nonzero exit. Parse every original marker
-- exactly once, including generation prerequisites of a selected negative case.
local function receipts(state, stdout, expected)
    local seen = {}
    if not os.isfile(stdout) then return "the native stdout log " .. stdout end
    for line in io.readfile(stdout, {encoding = "binary"}):gmatch("[^\r\n]+") do
        local kind, id, source = line:match("^FOUNDRY (%u+) ([a-z0-9%-]+) (%S+)$")
        if kind == "BEGIN" then
            state.active = id .. " [tools/foundry/" .. source .. "]"
        elseif line:match("^FOUNDRY PASS ") or line:match("^FOUNDRY GENERATED ") then
            assert(expected[line] and not seen[line], "Unexpected or duplicate receipt " .. line)
            seen[line] = true
            table.insert(state.record.receipts, line)
            print("%s", line)
        end
    end
    for marker in pairs(expected) do
        if not seen[marker] then
            return marker
        end
    end
end

-- Reuse Blender across cases but grant each request individually. Cancelling
-- does not kill an active export or discard already completed observations.
local function gated(state, stage, executable, arguments, env, stdout, stderr, expected)
    local process = import("core.base.process", {anonymous = true})
    local gate = path.join(state.dir, stage .. "-admissions")
    os.mkdir(gate)
    local pending = {}
    for marker in pairs(expected) do
        local kind, id, source = marker:match("^FOUNDRY (%u+) ([a-z0-9%-]+) (%S+)$")
        pending[kind .. "-" .. id] = id .. " [tools/foundry/" .. source .. "]"
    end
    local vars, envs = os.getenvs(), {}
    for name, value in pairs(env) do vars[name] = value end
    vars.WRECKSHOP_FOUNDRY_GATE = gate
    for name, value in pairs(vars) do table.insert(envs, name .. "=" .. value) end
    local proc = process.openv(executable, arguments, {
        curdir = state.dir, envs = envs, stdout = stdout, stderr = stderr
    })
    local status, cancelled
    try {
        function ()
            while true do
                local done, code = proc:wait(25)
                if done ~= 0 then
                    status = done == 1 and code or -1
                    break
                end
                for token, detail in pairs(pending) do
                    if not cancelled and os.isfile(path.join(gate, token .. ".request")) then
                        state.active = detail
                        if state.ctx.cancelled() then
                            io.writefile(path.join(gate, "cancel"), "cancel")
                            cancelled = true
                            break
                        end
                        io.writefile(path.join(gate, token .. ".start"), token)
                        pending[token] = nil
                    end
                end
            end
        end,
        finally {
            function (ok)
                if not ok then
                    io.writefile(path.join(gate, "cancel"), "cancel")
                    proc:wait(-1)
                end
                proc:close()
            end
        },
        catch { function () state.process_error = true end }
    }
    if state.process_error then raise("Foundry admission or process observation failed") end
    if status == 0 then
        for _, detail in pairs(pending) do
            return status, "Missing native admission for " .. detail
        end
    end
    return status
end

function execute(state, stage, executable, arguments, env, cases, expected)
    state.record.stage = stage
    state.active = cases[1].id .. " [" .. cases[1].source .. "]"
    assert(not state.ctx.cancelled(), "Cancelled before " .. stage)
    local stdout = path.join(state.dir, stage .. ".stdout.log")
    local stderr = path.join(state.dir, stage .. ".stderr.log")
    local code, reason
    -- Xmake can raise on open, wait or close. Retain any emitted markers and
    -- a failed process entry without publishing native arguments or environment.
    local process = {stage = stage, exit_code = -1}
    table.insert(state.record.processes, process)
    try {
        function ()
            if expected then
                code, reason = gated(state, stage, executable, arguments, env, stdout, stderr, expected)
            else
                code = os.execv(executable, arguments, {
                    curdir = state.dir, setenvs = env, stdout = stdout, stderr = stderr, try = true
                })
            end
            process.exit_code = code or -1
        end,
        catch { function () process.observation_failed = true end }
    }
    if process.observation_failed then
        code, reason = nil, "native process or admission observation failed"
    end
    local missing = receipts(state, stdout, expected or {})
    if code ~= 0 then
        raise("%s exited %s (%s), see %s", stage, tostring(code), tostring(reason or "native failure"), stderr)
    end
    if expected and reason then raise("%s", reason) end
    assert(not missing, stage .. " omitted " .. tostring(missing))
    assert(not state.ctx.cancelled(), "Cancelled after " .. stage)
end

function selected(state, stage, executable, args, env, cases, expected)
    for _, case in ipairs(cases) do
        state.active = case.id .. " [" .. case.source .. "]"
        assert(not state.ctx.cancelled(), "Cancelled before " .. case.id)
        table.insert(args, "--case")
        table.insert(args, case.selector)
    end
    execute(state, stage, executable, args, env, cases, expected)
end
