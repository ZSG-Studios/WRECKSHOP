local process = import("core.base.process")

function await_exit(wait, opt)
    if opt.started then opt.started() end
    local timeout = opt.timeout or -1
    local finished, status = wait(timeout)
    if finished == 0 and timeout > 0 and opt.expired then opt.expired() end
    return finished, status
end

function stop_pending(kill, wait)
    local termination_failed
    try {
        kill,
        catch {function () termination_failed = true end}
    }
    local reaped, exit = wait(5000)
    assert(reaped == 1 and type(exit) == "number", "native process reaping unconfirmed")
    assert(not termination_failed, "native process termination failed")
end

-- Xmake's scheduler can fail the whole caller on a Windows poller error. An
-- unregistered coroutine selects the native wait for the same process handle.
function native_call(action)
    return coroutine.wrap(action)()
end

-- Every other pipeline child wait goes through this. Only Windows has the
-- poller fault. An action must not tail-call os.execv, os.runv or os.iorunv:
-- Xmake finds their sandbox on the action's own frame.
function guarded(host, action)
    if host == "windows" then return native_call(action) end
    return action()
end

-- Pass a complete environment block. os.execv's envs option overlays the host.
function run(e, program, argv, opt)
    opt = opt or {}
    assert(path.is_absolute(program) and os.isfile(program), "required program missing " .. program)
    assert(not program:find("$(", 1, true), "unsupported substitution in program path")
    local vars = {}
    for k,v in pairs(e.envs) do vars[k] = v end
    for k,v in pairs(opt.envs or {}) do vars[k] = v end
    local envs = {}
    for k,v in pairs(vars) do table.insert(envs, k .. "=" .. v) end
    table.sort(envs)
    local stem = path.join(e.temp, hash.uuid4())
    local out, err = opt.stdout or stem .. ".stdout", opt.stderr or stem .. ".stderr"
    assert(not os.exists(out) and not os.exists(err) and not os.islink(out) and not os.islink(err), "capture already exists")
    local proc, finished, status, failure
    -- Cargo and every other build child runs under a coordinator, so a poller
    -- abort cannot be allowed to strand one, whichever route started it.
    local function wait(timeout)
        return guarded(e.host, function() return proc:wait(timeout) end)
    end
    try {
        function ()
            proc = assert(process.openv(program, argv, {curdir = opt.curdir or e.root, envs = envs,
                stdout = out, stderr = err}), "no process handle")
            finished, status = await_exit(wait, opt)
        end,
        catch {function () failure = true end},
        finally {function ()
            if proc then
                try {
                    function ()
                        if finished ~= 1 then
                            stop_pending(function () proc:kill() end, wait)
                        end
                    end,
                    finally {function () guarded(e.host, function() return proc:close() end) end}
                }
            end
        end}
    }
    -- Native errors can include environment values. Never echo the command or its environment.
    local name = path.filename(program)
    if failure or finished ~= 1 then raise("%s failed to start, wait or finish before its deadline", name) end
    if opt.exited then opt.exited(status) end
    if status ~= 0 and not (opt.allow_one and status == 1) then
        raise("%s failed with status %s (diagnostics %s)", name, tostring(status), err)
    end
    local stdout = not opt.binary and io.readfile(out, {encoding = "binary"}) or ""
    local stderr = io.readfile(err, {encoding = "binary"})
    if not opt.stdout then os.rm(out) end
    if not opt.stderr then os.rm(err) end
    return stdout, stderr
end
