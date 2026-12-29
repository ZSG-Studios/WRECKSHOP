-- This route only runs discovery's copied Xmake with one of two fixed
-- scripts. The missing control stops at common.checked's availability check.
local process = import("core.base.process",{anonymous=true})
local lease = import("timeout_lease",{rootdir=os.scriptdir(),anonymous=true})
local data = import("data",{rootdir=path.join(os.projectdir(),"tools/pipeline/core"),anonymous=true})
local files = import("files",{rootdir=path.join(os.projectdir(),"tools/pipeline/domains/build"),anonymous=true})
local controls = {
    slow={timeout=3000,body='io.writefile("entered", "yes")\nos.sleep(120000)'},
    partial={timeout=30000,body='print("CASES V1")'},
    missing={timeout=3000,body=""}
}

local function absent(file)
    assert(not os.exists(file) and not os.islink(file),"Reused timeout fixture output")
end

local function environment(e,id)
    local vars = e.envs
    local temp = path.join(e.root,".data/tmp")
    local expected = {
        WRECKSHOP_VALIDATION_SLOT=id.slot,WRECKSHOP_VALIDATION_DATA=e.data,
        WRECKSHOP_VALIDATION_JOB=id.job,WRECKSHOP_VALIDATION_STEP=id.step,
        XMAKE_GLOBALDIR=path.join(e.root,".data/global"),XMAKE_CONFIGDIR=path.join(e.root,".data/config"),
        XMAKE_PROGRAM_DIR=os.programdir(),TMP=temp,TEMP=temp,TMPDIR=temp,
        CARGO_NET_OFFLINE="true",CARGO_HOME=path.join(e.data,"cache/cargo"),CARGO_TARGET_DIR=path.join(e.data,"build")
    }
    for key,value in pairs(expected) do assert(vars[key] == value,"Wrong timeout environment for " .. key) end
    -- The fixture prepends only the recorded Xmake runtime to Build's selected PATH.
    local dirs = {path.directory(os.programfile()),path.directory(e.git),path.join(e.rust,"bin"),
                  path.join(e.rust,"lib/rustlib",e.target_triple,"bin")}
    for _,key in ipairs({"bin","zig","node"}) do
        local dir = key == "bin" and e.bin or e.paths[key]
        if dir then table.insert(dirs,dir) end
    end
    assert(e.temp == temp and vars.PATH == table.concat(table.join(dirs,e.system_paths),path.envsep()) and os.isdir(temp) and
           not os.islink(temp) and not os.islink(path.directory(temp)),"Wrong timeout runtime paths")
    local result,seen = {},{}
    for key,value in pairs(vars) do
        local upper = key:upper()
        assert(not seen[upper] and not key:find("[=%z]") and not value:find("%z") and
               not upper:match("^LUA") and not upper:match("^LD_") and not upper:match("^DYLD_") and (expected[key] or
               not (upper:match("^XMAKE_") or upper:match("^WRECKSHOP_"))),"Unexpected timeout environment")
        seen[upper] = true
        table.insert(result,key .. "=" .. value)
    end
    table.sort(result)
    return result
end

local function script_digest(control)
    return files.digest("function main()\n" .. control.body .. "\nend\n")
end

local function partial_output(stdout,stderr)
    assert(stdout:gsub("\r\n","\n") == "CASES V1\n" and stderr == "",
           "Unexpected partial worker capture")
    return stdout,stderr
end

-- Ordinary discovery keeps Build's normal process and cleanup path. Only the
-- private timeout case needs to distinguish a partial transcript from arbitrary
-- malformed output and an actual deadline from an early start or wait failure.
function ordinary(ctx,e)
    local invoke = e.invoke
    return function(env,program,argv,opt)
        local dir = opt.curdir
        local kind = path.filename(dir)
        local control = controls[kind]
        assert(env == e and not e.slot and (kind == "slow" or kind == "partial") and
               dir == path.join(e.root,kind) and opt.timeout == control.timeout and
               program == path.join(e.root,"xmake" .. e.exe_suffix) and
               #argv == 2 and argv[1] == "lua" and argv[2] == path.join(dir,"worker.lua") and
               files.file_hash(argv[2]) == script_digest(control) and
               files.file_hash(program) == files.file_hash(os.programfile()),
               "Unexpected ordinary timeout request")
        local marker = path.join(dir,"entered")
        absent(marker)
        assert(ctx.cancelled() == false,"Timeout fixture cancelled")
        local start,finish,stdout,stderr
        local options = {}
        for key,value in pairs(opt) do options[key] = value end
        options.started = function()
            opt.started()
            start = os.mclock()
        end
        options.exited = function(code)
            finish = os.mclock()
            opt.exited(code)
        end
        try {
            function() stdout,stderr = invoke(env,program,argv,options) end,
            catch {function(reason)
                if kind == "slow" and tostring(reason):find("before its deadline",1,true) then
                    assert(start and not finish and os.mclock()-start >= control.timeout and
                           files.file_hash(marker) == files.digest("yes"),"Unconfirmed slow worker deadline")
                end
                raise("%s",tostring(reason))
            end}
        }
        assert(kind == "partial" and start and finish and finish-start < control.timeout and
               ctx.cancelled() == false,"Unexpected ordinary timeout completion")
        return partial_output(stdout,stderr)
    end
end

local function previous(e,name,id)
    local dir = path.join(e.root,name)
    local script = path.join(dir,"worker.lua")
    local logs = path.join(dir,"native-logs/worker-rust")
    local record = data.read(path.join(dir,"result.json"))
    local exit = data.read(path.join(logs,"exit.json"))
    local command = data.read(path.join(logs,"command.json"))
    local started = data.read(path.join(logs,"started.json"))
    local child = command.fixture
    local reason = name == "slow" and "before its deadline" or "ABI guest case names or order differ"
    assert(child.slot == id.slot and child.step == id.step and child.job == id.job and child.run == id.run and child.control == name and
           record.error:find(reason,1,true) and type(exit.elapsed_ms) == "number" and exit.elapsed_ms >= 0 and
           type(exit.wait_ms) == "number" and exit.wait_ms >= 0 and exit.wait_ms <= exit.elapsed_ms and
           ((name == "slow" and exit.wait_ms >= controls.slow.timeout and exit.interrupted == true and
             files.file_hash(path.join(dir,"entered")) == files.digest("yes")) or
            (name == "partial" and exit.wait_ms < controls.partial.timeout and exit.exit_code == 0 and
             exit.interrupted == nil and os.filesize(path.join(logs,"stderr.log")) == 0 and
             io.readfile(path.join(logs,"stdout.log"),{encoding="binary"}):gsub("\r\n","\n") == "CASES V1\n")) and
           child.timeout == controls[name].timeout and child.program == id.program and
           command.program == "xmake" .. e.exe_suffix and command.executable_sha256 == id.program and
           command.argv_sha256 == files.digest("lua\0" .. script) and child.script_sha256 == script_digest(controls[name]) and
           child.script_sha256 == files.file_hash(script) and record.run == name and
           record.subject == "addons/rust/movement" and record.result == "fail" and record.exitCode == 1 and
           record.counts.fixtures == 1 and record.counts.started == 1 and record.counts.passed == 0 and
           started.started == true and type(started.start_time) == "number" and started.start_time == exit.start_time and
           exit.started == true and exit.reaped == true and type(exit.exit_code) == "number" and exit.status == exit.exit_code and
           type(exit.finished) == "number" and exit.finished >= exit.start_time and not exit.cleanup_error and not exit.capture_error and
           exit.timed_out == (name == "slow") and record.timed_out == exit.timed_out and
           record.child_exit == exit.exit_code and record.testLogSha256 == exit.stdout_sha256 and
           exit.stdout_sha256 == files.file_hash(path.join(logs,"stdout.log")) and
           exit.stderr_sha256 == files.file_hash(path.join(logs,"stderr.log")),
           "Missing earlier timeout control evidence")
end

-- Xmake does not report native kill success. A bounded wait must establish
-- the actual exit even if termination failed or cancellation ended capture.
local function cleanup(child,done,status,observed)
    local errors = {}
    local function attempt(phase,action)
        try {
            action,
            catch {function(reason) table.insert(errors,phase .. ": " .. tostring(reason)) end}
        }
    end
    if done ~= 1 then
        observed.interrupted = true
        attempt("terminate",function() child:kill() end)
        attempt("reap",function() done,status = child:wait(5000) end)
    end
    observed.reaped = done == 1 and type(status) == "number"
    if not observed.reaped then table.insert(errors,"Timeout worker reaping unconfirmed") end
    attempt("close",function() child:close() end)
    if #errors > 0 then observed.cleanup_error = table.concat(errors," / ") end
    return status
end

-- Bind everything before common.checked creates its command and stream records.
function bind(ctx,name,argv,label,opt)
    local e = assert(ctx.backlog_env,"Native fixture processes are forbidden")
    local dir = ctx.work_dir
    local kind = path.filename(dir)
    local control = assert(controls[kind],"Native fixture processes are forbidden")
    assert(label == "worker-rust" and dir == path.join(e.root,kind) and opt and opt.cwd == dir and
           opt.timeout == control.timeout and data.is_array(argv) and #argv == 2 and
           argv[1] == "lua" and argv[2] == path.join(dir,"worker.lua"),"Unexpected timeout fixture request")
    for key in pairs(opt) do assert(key == "cwd" or key == "timeout","Unexpected timeout option") end
    local id,active,check = lease.open(ctx)
    local env = environment(e,id)
    local script,exe = argv[2],path.join(e.root,"xmake" .. e.exe_suffix)
    local logs = path.join(dir,"native-logs/worker-rust")
    local out,err = path.join(logs,"stdout.log"),path.join(logs,"stderr.log")
    local script_sha,program_sha = script_digest(control),id.program
    id.control,id.timeout,id.script_sha256 = kind,control.timeout,script_sha
    local function inputs()
        assert(os.isdir(dir) and not os.islink(dir) and files.file_hash(script) == script_sha and
               files.file_hash(exe) == program_sha,"Changed timeout worker or script")
        absent(path.join(dir,"result.json"))
    end
    check()
    files.entries(e.root) -- Reject linked files or subdirectories in the writable case tree.
    inputs()
    absent(path.join(dir,"native-logs"))
    absent(path.join(dir,"entered"))
    if kind ~= "slow" then previous(e,"slow",id) else absent(path.join(e.root,"partial")) end
    if kind ~= "missing" then absent(path.join(e.root,"missing")) else
        previous(e,"partial",id)
        assert(name == path.join(dir,"missing-worker" .. e.exe_suffix),"Wrong missing executable")
        check()
        inputs()
        absent(path.join(dir,"native-logs"))
        absent(name)
        active()
        return {missing=true}
    end
    assert(name == exe,"Unexpected timeout executable")
    local used = false
    local function capture(options,observed)
        assert(not used and options.stdout == out and options.stderr == err and options.curdir == dir and
               not options.envs and options.timeout == control.timeout,"Changed timeout capture")
        used = true
        -- The caller wrote command.json since admission. Rebind the full lease before launch.
        check()
        inputs()
        assert(not os.islink(path.directory(logs)) and not os.islink(logs),"Linked timeout capture")
        local command = data.read(path.join(logs,"command.json"))
        assert(command.program == path.filename(exe) and command.executable_sha256 == program_sha and
               command.argv_sha256 == files.digest("lua\0" .. script),"Changed timeout command receipt")
        for key,value in pairs(id) do
            assert(command.fixture[key] == value,"Changed timeout fixture identity " .. key)
        end
        absent(path.join(logs,"started.json"))
        absent(path.join(logs,"exit.json"))
        absent(path.join(dir,"entered"))
        absent(out)
        absent(err)
        active()
        local child = assert(process.openv(exe,{"lua",script},{curdir=dir,stdout=out,stderr=err,envs=env}),
                             "Timeout worker did not start")
        local done,status,failure,expired
        local start = os.mclock()
        try {
            function()
                local deadline = start + control.timeout
                options.started()
                repeat
                    active()
                    local remaining = deadline - os.mclock()
                    done,status = child:wait(math.max(0,math.min(100,remaining)))
                    assert(done == 0 or done == 1,"Timeout worker wait failed")
                    -- A late normal exit is neither an on-time partial result nor a forced stop.
                    observed.wait_ms = os.mclock() - start
                    expired = observed.wait_ms >= control.timeout
                until done == 1 or expired
            end,
            catch {function(reason) failure = tostring(reason) end},
            finally {function() status = cleanup(child,done,status,observed) end}
        }
        if observed.reaped then options.exited(status) end
        observed.capture_error,observed.timed_out = failure,expired == true
        observed.elapsed_ms = os.mclock() - start
        if observed.cleanup_error then raise("%s",observed.cleanup_error) end
        assert(os.isdir(logs),"Missing timeout captures")
        files.directory(logs)
        observed.stdout_sha256,observed.stderr_sha256 = files.file_hash(out),files.file_hash(err)
        if failure then raise("%s",failure) end
        check()
        inputs()
        if expired then
            assert(kind == "slow" and observed.interrupted == true and
                   files.file_hash(path.join(dir,"entered")) == files.digest("yes"),
                   "Unexpected worker deadline")
            raise("Timeout worker did not finish before its deadline")
        end
        assert(status == 0 and kind == "partial","Unexpected timeout worker exit")
        return partial_output(io.readfile(out,{encoding="binary"}),io.readfile(err,{encoding="binary"}))
    end
    return {identity=id,capture=capture,logs=logs}
end
