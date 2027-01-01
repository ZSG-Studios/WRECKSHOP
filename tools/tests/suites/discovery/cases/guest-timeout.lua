function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local box = import("domains.verification.discovery.sandbox", {rootdir = base, anonymous = true})
    local native = import("domains.backlog.abi", {rootdir=base, anonymous=true})
    local tools = import("domains.backlog.common", {rootdir=base, anonymous=true})
    local function directory(dir)
        local checked = dir:match("^%a:$") and dir .. "/" or dir
        if checked == dir then
            local parent = path.directory(dir)
            if parent and #parent > 0 and #parent < #dir then directory(parent) end
        end
        assert(os.isdir(checked) and not os.islink(checked), "Missing or linked timeout fixture directory")
    end
    local function absent(file)
        assert(not os.exists(file) and not os.islink(file), "Reused timeout fixture output")
    end
    assert(row.id == "guest-timeout" and work_dir == path.join(ctx.work_dir, row.id),
           "Wrong timeout fixture root")
    assert(ctx.cancelled() == false, "Timeout fixture cancelled")
    if ctx.host == "windows" then
        local drive = assert(work_dir:gsub("\\", "/"):match("^(%a:)/"), "Expected Windows fixture drive")
        directory(drive .. "/")
        directory(drive)
    end
    directory(work_dir)
    local private = path.join(work_dir, ".data")
    absent(private)
    local pcall = import("lib.lua.pcall", {anonymous = true})
    local ok, err = pcall(directory, private)
    assert(not ok and tostring(err):find("Missing or linked timeout fixture directory", 1, true),
           "Timeout fixture admitted a missing directory")
    local e = box.environment(ctx, work_dir)
    local function request(dir)
        return {root=ctx.root, name="native-guests", work_dir=dir, cancelled=ctx.cancelled, backlog_env=e}
    end
    local check_lease
    if ctx.slot then
        local lease = import("domains.backlog.timeout_lease", {rootdir=base, anonymous=true})
        local _, _, check = lease.open(request(work_dir))
        check_lease = check
    end
    local function before_write(parent, destination)
        if check_lease then check_lease() end
        assert(ctx.cancelled() == false, "Timeout fixture cancelled")
        directory(parent)
        absent(destination)
    end
    -- Retain the same Xmake runtime and script search path in a private native output.
    local exe = path.join(work_dir, "xmake" .. e.exe_suffix)
    before_write(work_dir, exe)
    f.copy(os.programfile(), exe)
    assert(tools.sha256(exe) == tools.sha256(os.programfile()), "fixture executable changed")
    e.envs.PATH = path.directory(os.programfile()) .. path.envsep() .. e.envs.PATH
    local function attempt(name, script, deadline, reason)
        local dir = path.join(work_dir, name)
        local file = path.join(dir, "worker.lua")
        local program = script and exe or path.join(dir, "missing-worker" .. e.exe_suffix)
        before_write(work_dir, dir)
        os.mkdir(dir)
        before_write(dir, file)
        f.write(file, "function main()\n" .. (script or "") .. "\nend\n")
        local script_sha256 = tools.sha256(file)
        local receipt = {run=name, subject="addons/rust/movement", result="incomplete", counts={fixtures=1, started=0, passed=0}}
        try {
            function()
                local stdout = tools.checked(request(dir), program, {"lua", file}, "worker-rust", {cwd=dir, timeout=deadline})
                native.check_guest(tools.lines(stdout))
                receipt.result, receipt.counts.passed = "pass", 1
            end,
            catch {function(err) receipt.result, receipt.error = "fail", tostring(err) end}
        }
        local logs = path.join(dir, "native-logs/worker-rust")
        if script then
            local log, stderr = path.join(logs, "stdout.log"), path.join(logs, "stderr.log")
            directory(logs)
            for _, proof in ipairs({log, stderr, path.join(logs, "command.json"), path.join(logs, "started.json"),
                                    path.join(logs, "exit.json")}) do
                assert(os.isfile(proof) and not os.islink(proof), "Missing or linked timeout proof " .. proof)
            end
            local command = tools.read_json(path.join(logs, "command.json"))
            local started = tools.read_json(path.join(logs, "started.json"))
            local exit = tools.read_json(path.join(logs, "exit.json"))
            assert(command.program == path.filename(program) and command.executable_sha256 == tools.sha256(program) and
                   command.argv_sha256 == tools.digest("lua\0" .. file), "Wrong timeout command")
            if ctx.slot then
                local identity = assert(command.fixture, "missing timeout fixture identity")
                assert(identity.slot == ctx.slot and identity.job == ctx.job and identity.run == ctx.run_id and
                       identity.step == os.getenv("WRECKSHOP_VALIDATION_STEP") and identity.control == name and
                       identity.timeout == deadline and identity.script_sha256 == script_sha256 and
                       identity.program == command.executable_sha256, "wrong isolated timeout control")
            else
                assert(command.fixture == nil, "Unexpected isolated identity in ordinary timeout control")
            end
            assert(started.started == true and exit.started == true and type(started.start_time) == "number" and
                   started.start_time == exit.start_time and type(exit.finished) == "number" and
                   exit.finished >= exit.start_time and exit.reaped == true and type(exit.exit_code) == "number" and
                   exit.status == exit.exit_code and not exit.cleanup_error and not exit.capture_error and
                   exit.stdout_sha256 == tools.sha256(log) and exit.stderr_sha256 == tools.sha256(stderr),
                   "Missing or changed timeout capture")
            if name == "slow" then
                assert(exit.timed_out == true and exit.interrupted == true and
                       type(exit.wait_ms) == "number" and exit.wait_ms >= deadline,
                       "Timeout did not interrupt and reap a running worker")
            else
                assert(exit.timed_out == false and not exit.interrupted and exit.exit_code == 0 and
                       type(exit.wait_ms) == "number" and exit.wait_ms < deadline and
                       io.readfile(log, {encoding = "binary"}):gsub("\r\n", "\n") == "CASES V1\n" and
                       io.readfile(stderr, {encoding = "binary"}) == "", "Wrong partial worker capture")
            end
            receipt.counts.started = 1
            receipt.timed_out = exit.timed_out
            receipt.child_exit = exit.exit_code
            receipt.testLogSha256 = exit.stdout_sha256
        else
            absent(program)
            absent(path.join(dir, "native-logs"))
        end
        receipt.exitCode = receipt.result == "pass" and 0 or 1
        local saved = path.join(dir, "result.json")
        before_write(dir, saved)
        assert(not os.islink(file) and tools.sha256(file) == script_sha256, "Changed timeout fixture script")
        tools.write_json(saved, receipt)
        local result = tools.read_json(saved)
        assert(result.result == "fail" and result.exitCode ~= 0 and result.counts.fixtures == 1 and
               result.counts.started == (script and 1 or 0) and result.counts.passed == 0 and
               result.error:find(reason, 1, true), result.error or "bad guest failure attribution")
        return result
    end
    local before = os.time()
    local timed = attempt("slow", 'io.writefile("entered", "yes")\nos.sleep(120000)', 3000, "before its deadline")
    local marker = path.join(work_dir, "slow/entered")
    assert(timed.timed_out == true and os.isfile(marker) and not os.islink(marker) and
           tools.sha256(marker) == tools.digest("yes") and os.time()-before < 30,
           "timeout did not stop a running worker")
    attempt("partial", 'print("CASES V1")', 30000, "ABI guest case names or order differ")
    attempt("missing", nil, 3000, "Executable outside native outputs or unavailable")
    return true
end
