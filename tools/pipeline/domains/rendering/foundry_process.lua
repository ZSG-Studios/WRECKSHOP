-- Native argv only. Separate profiles let the checkout and the installed ZIP
-- exercise their own operator without touching the caller's Blender settings.
local bytes = import("core.base.bytes", {anonymous = true})

function profile(directory)
    os.mkdir(directory)
    local root = path.join(directory, "blender-user")
    local env = {BLENDER_USER_RESOURCES = root, PYTHONDONTWRITEBYTECODE = "1"}
    for _, name in ipairs({"CONFIG", "EXTENSIONS", "SCRIPTS", "DATAFILES"}) do
        env["BLENDER_USER_" .. name] = path.join(root, name:lower())
    end
    -- Blender keeps session files and its crash log in the temporary directory,
    -- which an open Blender of the caller shares. It falls back elsewhere when
    -- the directory is missing, so create it.
    local temp = path.join(root, "tmp")
    os.mkdir(temp)
    env.TEMP, env.TMP, env.TMPDIR = temp, temp, temp
    -- Inherited Blender and Python variables can add scripts or modules to the
    -- reviewed executables. Blank each one this profile does not set itself, and
    -- give another spelling of one it does set the same value.
    for name in pairs(os.getenvs()) do
        local upper = name:upper()
        if upper:find("^BLENDER_") or upper:find("^PYTHON") or env[upper] then
            env[name] = env[upper] or ""
        end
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
local function closed_log(file)
    if not os.isfile(file) or os.islink(file) then return end
    local raw = io.readfile(file, {encoding = "binary"})
    if type(raw) ~= "string" then return end
    local sha = #raw == 0 and "E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855"
        or hash.sha256(bytes(raw)):upper()
    return raw, {name = path.filename(file), bytes = #raw, sha256 = sha}
end

local function observe_log(process, stream, file)
    local raw
    try {
        function ()
            local content, pin = closed_log(file)
            assert(pin, "Missing or nonordinary Foundry " .. stream)
            raw, process[stream] = content, pin
        end,
        catch { function (err) process.log_errors[stream] = tostring(err) end }
    }
    return raw
end

function recheck_logs(state)
    for _, process in ipairs(state.record.processes) do
        for _, stream in ipairs({"stdout", "stderr"}) do
            local name = process.stage .. "." .. stream .. ".log"
            local pinned = process[stream]
            local _, current = closed_log(path.join(state.dir, name))
            assert(pinned and current and pinned.name == name
                and current.bytes == pinned.bytes and current.sha256 == pinned.sha256,
                "Changed original Foundry " .. process.stage .. " " .. stream)
        end
    end
end

local function receipts(state, process, raw, expected)
    local seen = {}
    if raw == nil then return "the native stdout log" end
    for line in raw:gmatch("[^\r\n]+") do
        local kind, id, source = line:match("^FOUNDRY (%u+) ([a-z0-9%-]+) (%S+)$")
        if kind == "BEGIN" then
            state.active = id .. " [tools/foundry/" .. source .. "]"
        elseif line:match("^FOUNDRY PASS ") or line:match("^FOUNDRY GENERATED ") then
            if expected[line] and not seen[line] then
                seen[line] = true
                table.insert(state.record.receipts, line)
                print("%s", line)
            else
                table.insert(process.receipt_errors, "Unexpected or duplicate receipt " .. line)
            end
        elseif line:match("^FOUNDRY FAIL ") then
            table.insert(process.failed_receipts, line)
        end
    end
    for marker in pairs(expected) do
        if not seen[marker] then
            return marker
        end
    end
end

-- Suite coordinators run on Xmake's scheduler, so every process wait here uses
-- the build route's native-wait guard on Windows.
local function native_wait(state)
    local build = import("tools.pipeline.domains.build.process", {rootdir = state.ctx.root, anonymous = true})
    return function (action)
        if state.ctx.host == "windows" then return build.native_call(action) end
        return action()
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
    local native = native_wait(state)
    local proc = process.openv(executable, arguments, {
        curdir = state.dir, envs = envs, stdout = stdout, stderr = stderr
    })
    local status, cancelled, lost
    try {
        function ()
            while true do
                local done, code = native(function () return proc:wait(25) end)
                if done ~= 0 then
                    -- Keep both: a failed wait and a real exit of -1 look alike.
                    local entry = state.record.processes[#state.record.processes]
                    lost = done ~= 1 and tostring(code) or nil
                    status = done == 1 and code or -1
                    entry.wait_result = done
                    entry.wait_error = lost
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
                -- A lost wait leaves the child running, like a raised error.
                if not ok or lost then
                    io.writefile(path.join(gate, "cancel"), "cancel")
                    native(function () return proc:wait(-1) end)
                end
                native(function () return proc:close() end)
            end
        },
        catch { function (err) state.process_error = tostring(err) end }
    }
    if state.process_error then
        raise("Foundry admission or process observation failed: %s", state.process_error)
    end
    -- Name a failed observation apart from the child's own exit status.
    if lost then return status, "native process wait failed: " .. lost end
    if status == 0 then
        for _, detail in pairs(pending) do
            return status, "Missing native admission for " .. detail
        end
    end
    return status
end

local function check_tool(tool, executable)
    assert(tool and os.isfile(executable) and not os.islink(executable)
        and os.filesize(executable) > 0 and hash.sha256(executable):upper() == tool.sha256,
        "Foundry producer differs from the pinned executable")
end

function execute(state, stage, executable, arguments, env, cases, expected)
    state.record.stage = stage
    state.active = cases[1].id .. " [" .. cases[1].source .. "]"
    assert(not state.ctx.cancelled(), "Cancelled before " .. stage)
    local stdout = path.join(state.dir, stage .. ".stdout.log")
    local stderr = path.join(state.dir, stage .. ".stderr.log")
    local code, reason
    local tool
    for _, pinned in pairs(state.record.tools) do
        if pinned.path == executable then tool = pinned end
    end
    check_tool(tool, executable)
    -- Xmake can raise on open, wait or close. Retain any emitted markers and
    -- a failed process entry without publishing native arguments or environment.
    local process = {stage = stage, exit_code = -1, tool_sha256 = tool.sha256, failed_receipts = state.data.array(), receipt_errors = state.data.array(), log_errors = {}}
    table.insert(state.record.processes, process)
    try {
        function ()
            if expected then
                code, reason = gated(state, stage, executable, arguments, env, stdout, stderr, expected)
            else
                local errors
                code, errors = native_wait(state)(function ()
                    -- Never tail-call here. Xmake's os.execv finds its sandbox on
                    -- the call stack, and this frame is the only one in the coroutine.
                    local status, failure = os.execv(executable, arguments, {
                        curdir = state.dir, setenvs = env, stdout = stdout, stderr = stderr, try = true
                    })
                    return status, failure
                end)
                if code ~= 0 and errors then process.native_error = tostring(errors) end
            end
            process.exit_code = code or -1
        end,
        catch { function (err)
            process.observation_failed = true
            process.observation_error = tostring(err)
        end }
    }
    if process.observation_failed then
        code, reason = nil, "native process or admission observation failed"
    end
    local raw = observe_log(process, "stdout", stdout)
    observe_log(process, "stderr", stderr)
    local missing = receipts(state, process, raw, expected or {})
    if code ~= 0 then
        raise("%s exited %s (%s), see %s", stage, tostring(code), tostring(reason or "native failure"), stderr)
    end
    check_tool(tool, executable)
    assert(process.stdout and process.stderr, stage .. " has incomplete native log custody")
    assert(#process.failed_receipts == 0, stage .. " reported a failed receipt")
    assert(#process.receipt_errors == 0, process.receipt_errors[1])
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
