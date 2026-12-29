local process = import("core.base.process")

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
    try {
        function ()
            proc = assert(process.openv(program, argv, {curdir = opt.curdir or e.root, envs = envs,
                stdout = out, stderr = err}), "no process handle")
            if opt.started then opt.started() end
            finished, status = proc:wait(opt.timeout or -1)
        end,
        catch {function () failure = true end},
        finally {function ()
            if proc then
                try {
                    function ()
                        if finished ~= 1 then
                            proc:kill()
                            local reaped, exit = proc:wait(5000)
                            assert(reaped == 1 and type(exit) == "number", "native process reaping unconfirmed")
                        end
                    end,
                    finally {function () proc:close() end}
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
