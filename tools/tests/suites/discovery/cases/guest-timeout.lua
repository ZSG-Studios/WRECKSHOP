function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local box = import("domains.verification.discovery.sandbox", {rootdir = base, anonymous = true})
    local native = import("domains.backlog.abi", {rootdir=base, anonymous=true})
    local tools = import("domains.backlog.common", {rootdir=base, anonymous=true})
    local function directory(dir)
        local parent = path.directory(dir)
        if #parent > 0 and #parent < #dir then directory(parent) end
        assert(os.isdir(dir) and not os.islink(dir), "Missing or linked timeout fixture directory")
    end
    local function absent(file)
        assert(not os.exists(file) and not os.islink(file), "Reused timeout fixture output")
    end
    assert(row.id == "guest-timeout" and work_dir == path.join(ctx.work_dir, row.id),
           "Wrong timeout fixture root")
    assert(ctx.cancelled() == false, "Timeout fixture cancelled")
    directory(work_dir)
    absent(path.join(work_dir, ".data"))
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
        local log = path.join(logs, "stdout.log")
        if script then
            local exit = tools.read_json(path.join(logs, "exit.json"))
            if ctx.slot then
                local command = tools.read_json(path.join(logs, "command.json"))
                local identity = assert(command.fixture, "missing timeout fixture identity")
                assert(identity.slot == ctx.slot and identity.job == ctx.job and identity.run == ctx.run_id and
                       identity.step == os.getenv("WRECKSHOP_VALIDATION_STEP") and identity.control == name and
                       identity.timeout == deadline and identity.script_sha256 == tools.sha256(file) and
                       identity.program == tools.sha256(exe) and identity.program == command.executable_sha256,
                       "wrong isolated timeout control")
                assert(exit.reaped == true and exit.stdout_sha256 == tools.sha256(log) and
                       exit.stderr_sha256 == tools.sha256(path.join(logs, "stderr.log")),
                       "missing or changed isolated timeout capture")
            end
            receipt.counts.started = exit.started and 1 or 0
            receipt.timed_out = exit.timed_out
            receipt.child_exit = exit.exit_code
            if os.isfile(log) then receipt.testLogSha256 = tools.sha256(log) end
        else
            assert(not os.exists(logs), "missing executable reached launch")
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
        return result, log
    end
    local before = os.time()
    local timed = attempt("slow", 'io.writefile("entered", "yes")\nos.sleep(120000)', 3000, "before its deadline")
    assert(timed.timed_out and os.isfile(path.join(work_dir, "slow/entered")) and os.time()-before < 30,
           "timeout did not stop a running worker")
    local partial, file = attempt("partial", 'print("CASES V1")', 30000, "ABI guest case names or order differ")
    assert(partial.child_exit == 0 and partial.timed_out == false and partial.testLogSha256 == tools.sha256(file),
           "changed partial worker evidence")
    attempt("missing", nil, 3000, "Executable outside native outputs or unavailable")
    return true
end
