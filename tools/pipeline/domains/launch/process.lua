-- The Rust supervisor is compiled only on a real invocation. Listing reads no tools.
local pcall = import("lib.lua.pcall", {anonymous=true})
local workspace = import("workspace",{rootdir=os.scriptdir(),anonymous=true})
local client_control = import("client_control",{rootdir=os.scriptdir(),anonymous=true})
local streams = import("streams",{rootdir=os.scriptdir(),anonymous=true})

-- This witness describes the original Windows Job Object after stop. The
-- terminal's remaining/held fields and stream states describe other facts.
function post_stop_job_empty(row,pid,capture)
    local observed = row.capture_status
    return row.post_stop_job_empty == true and row.pid == pid and
           type(observed) == "table" and observed.schema == 1 and observed.final == true and
           observed.pid == pid and observed.capture == capture
end

local function cancelled(ctx)
    if ctx.cancelled == nil then return false end
    local stop = ctx.cancelled()
    assert(type(stop) == "boolean", "unknown cancellation state")
    return stop
end

local function child_env(e, request)
    local env, pairs_list = {}, {}
    for k, v in pairs(e.envs) do env[k] = v end
    for k, v in pairs(request.envs or {}) do env[k] = v end
    if request.frame_control_requested ~= nil then
        local key = "WRECKSHOP_FRAME_CONTROL"
        local present = os.getenv(key) ~= nil
        local variants = {}
        for name in pairs(env) do
            if name:upper() == key then table.insert(variants,name) end
        end
        for _, name in ipairs(variants) do env[name] = nil end
        if request.frame_control_requested then
            env[key] = "1"
        elseif present or #variants > 0 then
            env[key] = ""
        end
    end
    for k, v in pairs(env) do table.insert(pairs_list, k .. "=" .. v) end
    table.sort(pairs_list)
    return pairs_list
end

function environment(ctx)
    local isolated = workspace.selected(ctx)
    if ctx._launch_environment then
        if isolated then workspace.environment(ctx,ctx._launch_environment) end
        return ctx._launch_environment
    end
    local opts = {rootdir=ctx.root, anonymous=true}
    local e = import("tools.pipeline.core.build", opts).env(ctx)
    local backend = import("tools.pipeline.backends." .. e.host .. ".launch", opts)
    backend.configure(ctx,e)
    if isolated then workspace.environment(ctx,e) end
    e.suffix = e.exe_suffix
    assert(os.isfile(e.cargo) and os.isfile(e.rustc) and e.linker and os.isfile(e.linker),
        "missing prepared native Rust toolchain or linker")
    local root = ctx.root
    if ctx.launch_record then ctx.launch_record.phase = "verify-installation" end
    local installation = import("tools.pipeline.domains.build.installation",opts)
    e.installation = installation.verify(e,false,{rust=true,zig=true})
    if ctx.launch_record then
        ctx.launch_record.phase = "verify-workspace"
        ctx.launch_record.toolchain = e.installation
    end
    local build_process = import("tools.pipeline.domains.build.process", opts)
    local function capture(program, args)
        local stdout = build_process.run(e,program,args,{timeout=30000})
        return stdout:trim()
    end
    assert(path.absolute(capture(e.git,{"rev-parse","--show-toplevel"})) == path.absolute(root) and
        capture(e.git,{"symbolic-ref","HEAD"}) == "refs/heads/main", "launch requires the selected main checkout")
    local version = capture(e.rustc,{"-vV"})
    assert(version:find("host: " .. e.target_triple,1,true) and version:find("release: " .. e.version,1,true),
           "compiler does not match reviewed release and host")
    ctx._launch_environment = e
    return e
end

local function compact_role_cost(ctx,sha)
    return ctx.name == "launch-entry" and ctx.scope == "case" and ctx.offline == true and
           type(ctx.cases) == "table" and #ctx.cases == 1 and
           (ctx.cases[1].id == "role-verification-cost" or ctx.cases[1].id == "private-helper-binding-cost") and
           ctx.compact_role_publication_sha256 == sha
end

local function compact_supervisor(ctx,e)
    local sha = e.compact_role_publication_sha256
    if not sha or not e.compact_role_images then return false end
    -- Launch session records this pin only after validating explicit EarlyMovement.
    local live = ctx.command == "live-session" and not ctx.offline and ctx.launch_record and
                 ctx.launch_record.compactRolePublicationSha256 == sha
    if not live and not compact_role_cost(ctx,sha) then return false end
    assert(ctx.host == "windows" and ctx.target == "windows" and ctx.host_arch == "x86_64" and
           ctx.target_arch == "x86_64" and e.native_process_wait and not e.slot and not ctx.slot and
           not ctx.data_root and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),"Expected primary Windows compact supervisor")
    return true
end

local function helper(ctx,e)
    local compact = compact_supervisor(ctx,e)
    if e.image then
        assert(e.compact_supervisor == compact and hash.sha256(e.image) == e.identity, "supervisor image changed")
        return e.image
    end
    local opts = {rootdir=ctx.root,anonymous=true}
    local builder = import("tools.pipeline.domains.build.cargo",opts)
    if ctx.launch_record then ctx.launch_record.phase = "build-supervisor" end
    local data = import("tools.pipeline.core.data",opts)
    local target = path.join(e.output,"pipeline/launch",ctx.host,ctx.host_arch)
    if compact then target = path.join(target,"compact-dev") end
    local source = path.join(ctx.root,"tools/pipeline/domains/launch/native")
    local manifest = path.join(source,"Cargo.toml")
    local main = path.join(source,"src/main.rs")
    local image = path.join(target,e.target_triple,"debug","wreckshop-launch" .. e.suffix)
    local claim = path.join(e.data,"locks/launch-supervisor.lock")
    return e.files.exclusive(claim,function()
        local options = {timeout=180000,curdir=ctx.root}
        local build_receipt = compact and path.join(ctx.work_dir,"supervisor-build.json")
        if build_receipt then
            assert(not os.exists(build_receipt) and not os.islink(build_receipt),"Prior compact supervisor build receipt")
        end
        if e.slot or compact then
            options.stdout = path.join(ctx.work_dir,"supervisor-build.jsonl")
            options.stderr = path.join(ctx.work_dir,"supervisor-build.err")
        end
        local argv = {compact and "rustc" or "build","--offline","--locked","--manifest-path",manifest,
            "--target",e.target_triple,"--target-dir",target,"--message-format=json-render-diagnostics","--bin","wreckshop-launch"}
        if compact then table.join2(argv,{"--profile","dev","--","-C","strip=debuginfo"}) end
        local output = builder.invoke(ctx,e,argv,options)
        local found,finished = 0,false
        for line in output:gmatch("[^\r\n]+") do
            local row = data.decode(line,"supervisor Cargo output")
            if compact then assert(not finished,"Unexpected data after compact supervisor Cargo result") end
            if row.reason == "compiler-artifact" and type(row.executable) == "string" then
                local matches = path.absolute(row.executable) == image and row.target.name == "wreckshop-launch" and
                                path.absolute(row.target.src_path) == main
                if compact then
                    assert(matches and row.profile.test == false and table.concat(row.target.kind,",") == "bin" and
                           path.absolute(row.manifest_path) == manifest,"Unexpected compact supervisor Cargo artifact")
                end
                if matches then found = found + 1 end
            elseif compact and row.reason == "build-finished" then
                assert(found == 1 and row.success == true,"Incomplete compact supervisor Cargo result")
                finished = true
            end
        end
        assert(found == 1 and (not compact or finished) and os.isfile(image) and not os.islink(image),
               "missing matching launch supervisor artifact")
        local private = path.join(ctx.work_dir,path.filename(image))
        assert(not os.exists(private) and not os.islink(private), "supervisor image already present")
        local cargo_bytes = compact and os.filesize(image)
        local cargo_sha = e.files.file_hash(image)
        e.files.publish(image,private,cargo_sha)
        local private_identity = hash.sha256(private)
        if compact then
            local copied_bytes, copied_sha = os.filesize(private), private_identity:upper()
            assert(cargo_bytes > 0 and cargo_bytes == copied_bytes and cargo_sha == copied_sha,
                   "Compact supervisor copy differs from Cargo output")
            local proof = {
                schema=1,policy="compact-dev",target=e.target_triple,targetDir=target,arguments=argv,
                compactRolePublicationSha256=e.compact_role_publication_sha256,
                manifestSha256=e.files.file_hash(manifest),lockSha256=e.files.file_hash(path.join(source,"Cargo.lock")),
                mainSha256=e.files.file_hash(main),compilerSha256=e.files.file_hash(e.rustc),
                cargoExecutable=image,cargoBytes=cargo_bytes,cargoSha256=cargo_sha,
                copiedExecutable=private,copiedBytes=copied_bytes,copiedSha256=copied_sha,
                cargoStdoutSha256=e.files.digest(output),cargoStderrSha256=e.files.digest(
                    io.readfile(options.stderr,{encoding="binary"}))
            }
            data.write(build_receipt,proof)
            ctx.launch_record.supervisorBuild = proof
        end
        -- A failed compact proof must not leave a reusable prepared image.
        e.image, e.identity, e.compact_supervisor = private, private_identity, compact
        return private
    end)
end

local function role_hashing_available(ctx,e)
    return ctx.host == "windows" and ctx.target == "windows" and e.native_process_wait and
           not ctx.slot and not e.slot and not ctx.data_root and not os.getenv("WRECKSHOP_VALIDATION_SLOT")
end

local function install_role_hashing(ctx,e,image,observe)
    if e.role_hash_image then
        assert(e.role_hash_image == image,"Changed role hashing supervisor")
        assert(e.role_hash_observer == observe,"Changed role hashing observer")
        return
    end
    local approved = {}
    if e.compact_role_publication_sha256 then
        local images = assert(e.compact_role_images,"Unbound compact role hashing paths")
        for _,role in ipairs({"client","server","worker"}) do approved[images[role]] = role end
    else
        for _,root in ipairs({e.role_root,path.join(e.role_root,"gameplay-trial")}) do
            approved[path.join(root,"server","wreckshop.exe")] = true
            approved[path.join(root,"server","wreckshop-worker.exe")] = true
            approved[path.join(root,"client","wreckshop.exe")] = true
            approved[path.join(root,"client","wreckshop-client-incompatible.exe")] = true
        end
    end
    local build_process = import("tools.pipeline.domains.build.process",{rootdir=ctx.root,anonymous=true})
    local files = table.copy(e.files)
    local original_hash = files.file_hash
    local identity = e.identity
    local function check_owner(file)
        assert(role_hashing_available(ctx,e) and not cancelled(ctx),"Inactive launch role hashing")
        assert(path.is_absolute(file) and os.isfile(file) and not os.islink(file),"Missing ordinary role file")
        assert(e.image == image and e.identity == identity and os.isfile(image) and not os.islink(image) and
               original_hash(image) == identity:upper(),"Role hashing supervisor changed")
    end
    function files.file_hash(file)
        local role = approved[file]
        if not role then return original_hash(file) end
        local totals
        local scope = type(role) == "string" and e.live_role_hash_timing
        if scope then
            totals = scope[role]
            if not totals then
                totals = {attempts=0,samples=0,preMs=0,openMs=0,waitMs=0,returnMs=0,postMs=0}
                scope[role] = totals
            end
            totals.attempts = totals.attempts + 1
        end
        local measured = observe or totals
        local entered = measured and os.mclock()
        check_owner(file)
        local deadline = e.role_hash_deadline
        local remaining = deadline and math.floor(deadline-os.mclock()) or 30000
        assert(remaining > 0,"Role hashing deadline expired")
        local options = {curdir=ctx.root,timeout=math.min(remaining,30000)}
        local dispatch,opened,exited
        if measured then
            options.started = function() opened = os.mclock() end
            options.exited = function() exited = os.mclock() end
            dispatch = os.mclock()
        end
        local stdout,stderr = build_process.run(e,image,{"role-sha256",file},options)
        local returned = measured and os.mclock()
        check_owner(file)
        assert(not deadline or os.mclock() < deadline,"Role hashing deadline expired")
        local digest = stdout:match("^([0-9A-F]+)\n$")
        assert(digest and #digest == 64 and stderr == "","Invalid native role SHA-256 result")
        if measured then
            local finished = os.mclock()
            local valid = opened and exited and entered <= dispatch and dispatch <= opened and
                          opened <= exited and exited <= returned and returned <= finished
            if observe then assert(valid,"Invalid role hash clock observations") end
            if valid then
                local sample = {preMs=dispatch-entered,openMs=opened-dispatch,waitMs=exited-opened,
                                returnMs=returned-exited,postMs=finished-returned}
                if observe then observe(file,sample) end
                if totals then
                    totals.samples = totals.samples + 1
                    for name,value in pairs(sample) do totals[name] = totals[name] + value end
                end
            end
        end
        return digest
    end
    e.files, e.role_hash_image, e.role_hash_observer = files, image, observe
end

-- A nested confirmation owns its own aggregates. Restore the enclosing scope
-- on failure as well, so unrelated checks and teardown cannot contribute.
function with_live_role_hash_timing(ctx,totals,action,...)
    local e = ctx._launch_environment
    if not e or not e.role_hash_image or not e.compact_role_publication_sha256 then return action(...) end
    local previous = e.live_role_hash_timing
    e.live_role_hash_timing = totals
    local ok, result = pcall(action,...)
    e.live_role_hash_timing = previous
    if not ok then raise("%s",result) end
    return result
end

-- The caller prepares the original helper before starting a session clock.
function prepare(ctx)
    local e = environment(ctx)
    assert(not cancelled(ctx), "cancelled before process setup")
    local image = helper(ctx,e)
    if ctx.command == "live-session" and role_hashing_available(ctx,e) then install_role_hashing(ctx,e,image) end
    return image
end

-- The registered cost case uses the same native path and compares the
-- original Xmake digest independently of this wrapper.
function prepare_role_hashing(ctx,observe)
    assert(observe == nil or type(observe) == "function","Expected a role hash observer")
    assert(ctx.name == "launch-entry" and (ctx.scope == "case" or ctx.scope == "suite") and ctx.offline == true and
           ctx.host_arch == "x86_64" and ctx.target_arch == "x86_64","Expected registered Windows role cost context")
    local e = environment(ctx)
    assert(role_hashing_available(ctx,e) and not cancelled(ctx),"Inactive role cost preparation")
    local compact = ctx.compact_role_publication_sha256
    if compact ~= nil then
        assert(compact_role_cost(ctx,compact) and type(compact) == "string" and
               #compact == 64 and compact:match("^[0-9A-F]+$"),
               "Expected explicit compact publication for the focused role cost case")
        local public = import("tools.pipeline.domains.launch.public",{rootdir=ctx.root,anonymous=true})
        public.bind_compact(ctx,e,compact)
        e.role_root = path.join(e.output,"live","compact-dev")
    end
    install_role_hashing(ctx,e,helper(ctx,e),observe)
    return e
end

local function reject(ctx, reason, dir)
    ctx.launch_failure = reason
    raise("%s [%s]",reason,dir)
end

function start(ctx, request)
    local e = environment(ctx)
    assert(not cancelled(ctx), "cancelled before process setup")
    local dir, cwd, ms = request.dir, request.cwd, request.timeout_ms
    assert(path.is_absolute(dir) and path.is_absolute(cwd) and os.isdir(cwd), "missing absolute launch paths")
    if e.slot then workspace.child(ctx,e,request) end
    assert(type(ms) == "number" and ms == math.floor(ms) and ms > 0 and ms <= 86400000, "invalid launch deadline")
    assert(not os.exists(dir) and not os.islink(dir), "process output already exists")
    os.mkdir(dir)
    -- No process exists for this directory until the native start below.
    ctx.unspawned_roles = ctx.unspawned_roles or {}
    ctx.unspawned_roles[dir] = true
    local image = helper(ctx,e)
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root, anonymous=true})
    local exit_data,exit_identity = data,nil
    if request.moving_exit_qpc then
        local dir = path.join(ctx.root,"tools/pipeline/domains/gameplay")
        exit_identity = import("session.identity",{rootdir=dir,anonymous=true})
        exit_data = exit_identity.codec(dir,data)
    end
    local process = import("core.base.process",{anonymous=true})
    local lifecycle = import("tools.pipeline.domains.launch.status",{rootdir=ctx.root,anonymous=true})
    local attempt = {substep="prepare-process", directory=path.relative(dir,ctx.work_dir):gsub("\\","/")}
    if ctx.launch_record then
        ctx.launch_record.phase = "prepare-process"
        table.insert(ctx.launch_record.processes,attempt)
    end
    local capture = hash.uuid4():gsub("%-",""):lower()
    if request.replacementTiming then request.replacementTiming.capture = capture end
    local function replacement_snapshot(marker,source)
        local timing = request.replacementTiming
        if not timing then return end
        local live = marker.capture_status
        if type(live) ~= "table" or live.capture ~= capture or live.pid ~= marker.pid or
           (timing.pid and live.pid ~= timing.pid) or live.clock ~= "supervisor-instant" then return end
        local function ns(v)
            if type(v) == "number" and v % 1 == 0 and v >= 0 and v <= 9007199254740991 then return v end
        end
        local begin,finish = ns(live.native_start_begin_ns),ns(live.native_start_end_ns)
        if not begin or not finish or begin > finish then return end
        local native = {clock=live.clock,source=source,capture=capture,pid=live.pid,
            startBeginNs=begin,startEndNs=finish}
        if type(live.streams) == "table" then
            for _,stream in ipairs(live.streams) do
                if type(stream) == "table" and (stream.name == "stdout" or stream.name == "stderr") then
                    native[stream.name.."FirstReadNs"] = ns(stream.first_read_ns)
                end
            end
        end
        timing.supervisor = native
    end
    local args = {"supervise",dir,cwd,tostring(ms),tostring(os.getpid()),capture}
    local binding = client_control.bind(ctx,request,attempt,data,capture)
    if request.control then
        assert(not request.argv and (request.control == "leftover-process" or request.control == "leftover-grandchild"
            or request.control == "extra-process"), "unsupported tree control")
        table.insert(args,"control")
        table.insert(args,request.control)
    else
        assert(type(request.argv) == "table" and #request.argv > 0, "missing executable")
        assert(not request.steady_window_mode or
               (type(ctx.select_steady_initial_windows) == "function" and request.stream_status and
                not request.lifecycle and request.argv[2] == "--join" and request.argv[3] == "movement"),
               "Invalid initial Steady window supervisor route")
        -- Carry the nomination in the existing supervisor mode field. Child argv is unchanged.
        table.insert(args,request.steady_window_mode or request.lifecycle or
                     (request.stream_status and "live" or "run"))
        for index, value in ipairs(request.argv) do
            assert(type(value) == "string" and not value:find("%z"), "invalid process argument")
            if index == 1 then
                if value == "cargo" then value = e.cargo elseif value == "git" then value = e.git end
                value = path.absolute(value,ctx.root)
                assert(os.isfile(value), "required executable is missing")
                if value == e.cargo then
                    local argv = {}
                    for i=2,#request.argv do table.insert(argv,request.argv[i]) end
                    local cargo = import("tools.pipeline.domains.build.cargo",{rootdir=ctx.root,anonymous=true})
                    local output = cargo.arguments(e,argv,{curdir=cwd})
                    while #output >= #ctx.root do
                        assert(not os.islink(output), "linked Cargo output")
                        output = path.directory(output)
                    end
                    -- Supervised Cargo runs cannot delegate execution to the build runner.
                    -- Recheck its recorded inputs at this invocation as well.
                    local install = import("tools.pipeline.domains.build.installation",{rootdir=ctx.root,anonymous=true})
                    assert(install.verify(e,false,{rust=true,zig=true}) == e.installation, "changed toolchain")
                    for _, name in ipairs({"config","config.toml"}) do
                        local candidate = path.join(e.cargo_home,name)
                        assert(not os.exists(candidate) and not os.islink(candidate), "external Cargo settings")
                    end
                    local current = ctx.root
                    while true do
                        for _, name in ipairs({"config","config.toml"}) do
                            if current ~= ctx.root or name ~= "config.toml" then
                                local file = path.join(current,".cargo",name)
                                assert(not os.exists(file) and not os.islink(file), "external Cargo settings")
                            end
                        end
                        local parent = path.directory(current)
                        if not parent or #parent >= #current or #parent == 0 then break end
                        current = parent
                    end
                end
            end
            table.insert(args,value)
        end
    end
    if request.stream_status then
        -- Bind the copied executable and script paths to this attempt before native start.
        local script = lifecycle.script_argument(args)
        if e.role_hash_image then
            local prior_deadline = e.role_hash_deadline
            e.role_hash_deadline = request.deadline
            local ok, failure = pcall(request.verify,args[8],script,attempt)
            e.role_hash_deadline = prior_deadline
            if not ok then raise("%s",failure) end
        else
            request.verify(args[8],script,attempt)
        end
    elseif request.verify then request.verify() end
    assert(not cancelled(ctx), "cancelled before native start")
    if request.deadline then
        local left = math.floor(request.deadline - os.mclock())
        lifecycle.start_deadline(attempt,0,left)
        ms = math.min(left, ms)
        args[4] = tostring(ms)
    end
    data.write(path.join(dir,"supervisor.json"),{sha256=e.identity, host=ctx.host, target=ctx.target, timeout_ms=ms,
                                                capture=capture})
    local cancel = path.join(dir,"cancel")
    local proc, status, closing, finished
    if e.slot then assert(not cancelled(ctx),"cancelled before isolated supervisor start") end
    local start = os.mclock()
    local observe_logs, drain = streams.monitor(data,capture,dir,start,{host=ctx.host,deadline=request.deadline})
    attempt.capture = capture
    attempt.substep = "start-supervisor"
    if ctx.launch_record then ctx.launch_record.phase = attempt.substep end
    local options = {curdir=ctx.root,envs=child_env(e,request),
        stdout=path.join(dir,"supervisor.log"),stderr=path.join(dir,"supervisor.err")}
    assert(not cancelled(ctx), "cancelled before native supervisor start")
    if request.deadline then lifecycle.start_deadline(attempt, os.mclock(), request.deadline) end
    local ok = pcall(function()
        proc = process.openv(image,args,options)
    end)
    if not ok or not proc then
        reject(ctx,"native supervisor failed to start",dir)
    end
    -- The marker stays until a process handle exists.
    ctx.unspawned_roles[dir] = nil
    attempt.frameControlRequested = request.frame_control_requested
    attempt.substep = "observe-process"
    if ctx.launch_record then ctx.launch_record.phase = attempt.substep end

    -- Xmake's scheduler can fail the whole caller on a Windows poller error,
    -- and its process poller has no timer for timeout zero. An unregistered
    -- coroutine selects the native wait for the same owned process handle.
    local function process_call(action)
        if ctx.host == "windows" then return coroutine.wrap(action)() end
        return action()
    end

    local function wait_supervisor(timeout)
        return process_call(function() return proc:wait(timeout) end)
    end

    local function stop()
        if not finished and status == nil and not os.exists(cancel) then
            io.writefile(cancel,"cancel\n")
        end
    end
    local function poll(wait)
        if status ~= nil then return true end
        assert(not finished, "process already closed")
        if cancelled(ctx) or (request.deadline and os.mclock() >= request.deadline) then stop() end
        local done, code = wait_supervisor(wait or 0)
        if done == 1 then
            assert(type(code) == "number","missing supervisor status")
            status, attempt.outer = code, code
            return true
        end
        assert(done == 0 and os.mclock() - start <= ms + 30000, "supervisor observation deadline")
        return false
    end

    local function child_exit(with_digest)
        local marker = path.join(dir,"exit.json")
        if not os.isfile(marker) then return nil end
        local raw = io.readfile(marker,{encoding="binary"})
        local exit = (with_digest and exit_data or data).decode(raw,marker)
        assert(exit.schema == 1 and exit.capture == capture and type(exit.pid) == "number" and exit.pid > 0 and type(exit.code) == "number"
            and exit.code % 1 == 0 and exit.code >= -2147483648 and exit.code <= 2147483647,
            "invalid child exit marker")
        if with_digest then
            local bytes = import("core.base.bytes", {anonymous=true})
            return exit, hash.sha256(bytes(raw)):upper()
        end
        return exit
    end

    local function log_status(pid,diagnostic)
        if diagnostic then diagnostic.category = "active-running-marker" end
        assert(request.stream_status and not finished and status == nil,"No active stream capture")
        local running = data.read(path.join(dir,"running.json"))
        assert(running.schema == 1 and running.pid == pid and running.capture == capture,"Changed log capture owner")
        return observe_logs(pid,diagnostic)
    end

    local function observe_client(event,pid)
        assert(binding and not finished,"No original client observation channel")
        local function current()
            assert(not cancelled(ctx) and os.mclock() < request.deadline and not os.exists(cancel),
                   "Client observation cancelled or expired")
        end
        return binding.request(event,pid,poll,child_exit,current)
    end

    local function finish(cleanup_only)
        assert(not finished, "duplicate process close")
        attempt.closed = false
        local close_by = cleanup_only and os.mclock()+15000
        local observed = pcall(function()
            while not poll(75) do
                assert(not close_by or os.mclock() < close_by,"owned supervisor teardown timeout")
            end
        end)
        local steps = {}
        if not observed then
            table.insert(steps,{reason="cancel failed",action=stop})
            table.insert(steps,{reason="unresolved native supervisor",action=function()
                local done, code = wait_supervisor(close_by and math.max(0,close_by-os.mclock()) or 15000)
                if done ~= 1 then return false end
                status, attempt.outer = code, code
                return true
            end})
        end
        table.insert(steps,{reason="supervisor close failed",action=function()
            return process_call(function() return proc:close() end)
        end})
        closing = lifecycle.cleanup(nil,steps)
        attempt.cleanup_failed = closing ~= nil or not observed
        finished = true
        local terminal = path.join(dir,"terminal.json")
        local function failure(primary)
            attempt.reason = primary
            if closing then primary = primary .. "; " .. closing end
            reject(ctx,primary,dir)
        end
        if not os.isfile(terminal) then
            local no_child = path.join(dir,"no-child.json")
            if os.isfile(no_child) then
                local row = data.read(no_child)
                assert(row.schema == 1 and row.spawned == false and row.cancelled == true and status == 1 and
                       row.cleanup_failed == false and not os.exists(path.join(dir,"running.json")),
                       "Unconfirmed pre-start cancellation")
                attempt.substep,attempt.spawned = "cancelled-before-start",false
                attempt.closed = not attempt.cleanup_failed
                if cleanup_only and attempt.closed then return row end
                failure("Cancelled before native start")
            end
            attempt.cleanup_failed = true
            local kind = "observation unavailable"
            local failed = path.join(dir,"start-failed.json")
            if os.isfile(failed) then
                local info = data.read(failed)
                replacement_snapshot(info,"start-failed.json")
                attempt.start = lifecycle.start_category("native-start",info.kind,info.os_error)
                kind = attempt.start.kind
                if info.drained ~= true then kind = kind .. ", log drain failed" end
            end
            if os.isfile(path.join(dir,"unresolved-child.json")) then kind = kind .. ", suspended child unresolved" end
            if os.isfile(path.join(dir,"observation-failed.json")) then
                local failed = data.read(path.join(dir,"observation-failed.json"))
                replacement_snapshot(failed,"observation-failed.json")
                if failed.capture_status and failed.capture_status.capture == capture and
                   failed.capture_status.pid == failed.pid then
                    for _,stream in ipairs(failed.capture_status.streams) do
                        if stream.state == "faulted" then kind = "log capture failed" end
                    end
                end
                if failed.cleanup_failed ~= false then kind = kind .. ", cleanup failure" end
            end
            failure("Native launcher " .. kind)
        end
        assert(not os.islink(terminal),"Expected ordinary terminal observation")
        local terminal_raw = io.readfile(terminal,{encoding="binary"})
        local row = data.decode(terminal_raw,terminal)
        assert(row.schema == 1 and type(row.code) == "number" and row.code % 1 == 0 and type(row.started) == "number"
            and row.started >= 1 and row.started % 1 == 0 and data.is_array(row.remaining) and type(row.held) == "boolean" and
            type(row.pid) == "number" and row.pid > 0, "incomplete terminal observation")
        local bytes = import("core.base.bytes", {anonymous=true})
        attempt.pid, attempt.code, attempt.terminal_sha256 = row.pid, row.code, hash.sha256(bytes(terminal_raw))
        replacement_snapshot(row,"terminal.json")
        attempt.substep = "verify-terminal"
        attempt.cleanup_failed = attempt.cleanup_failed or row.cleanup_failed ~= false
        local running_file = path.join(dir,"running.json")
        local raw = io.readfile(running_file,{encoding="binary"})
        local running = data.decode(raw,running_file)
        assert(running.schema == 1 and running.pid == row.pid and running.capture == capture, "terminal process identity differs")
        if attempt.runningSha256 then
            assert(hash.sha256(bytes(raw)):upper() == attempt.runningSha256,"Original supervisor start changed")
        end
        if ctx.host == "windows" and post_stop_job_empty(row,running.pid,capture) then
            attempt.postStopJobEmpty = true
        end
        local job_confirmed = ctx.host ~= "windows" or attempt.postStopJobEmpty == true
        local drain_diagnostic = {}
        local drained, observation = pcall(drain,row,drain_diagnostic)
        if drained then
            attempt.streams = observation
        else
            attempt.cleanup_failed = true
            attempt.drainFailure = drain_diagnostic
        end
        local exited, exit_sha = child_exit(true)
        if exited or (drained and row.timed_out == false and row.cancelled == false) then
            assert(exited and exited.pid == row.pid and exited.code == row.code, "terminal exit identity differs")
        end
        attempt.closed = not attempt.cleanup_failed and job_confirmed
        if attempt.closed and exited and type(exited.startedAt) == "string" and type(exited.exitedAt) == "string" then
            assert(exited.startedAt < exited.exitedAt,"Invalid original supervisor UTC lifetime")
            attempt.startedAt, attempt.exitedAt = exited.startedAt, exited.exitedAt
            attempt.birthId, attempt.exitTime = exited.birthId, exited.exitTime
            attempt.exitSha256 = exit_sha
            if request.moving_exit_qpc then
                local qpc,hz = exited.exitObservedQpc,exited.exitQpcHz
                -- The lossless decoder preserves wide integers without rounding.
                local function positive_integer(value)
                    return exit_identity.wide(value) or (type(value) == "number" and value > 0)
                end
                if positive_integer(qpc) and positive_integer(hz) then
                    attempt.exitObservedQpc,attempt.exitQpcHz = qpc,hz
                end
            end
        end
        local reason = {}
        if row.timed_out ~= false then table.insert(reason,"timeout") end
        if cleanup_only and row.cancelled == true and row.timed_out == false and observed and attempt.closed
            and status == 1 and not closing and request.allow_failure and os.isfile(cancel) then
            attempt.substep = "cancelled-and-cleaned"
            return row
        end
        local problem, disagreement = lifecycle.native_failure(status,row.code,request.allow_failure)
        if problem and row.code ~= 0 and (exited or drained or request.allow_failure) then table.insert(reason,problem) end
        if not drained then table.insert(reason,"log capture or final drain failed") end
        if row.cancelled ~= false or (not cleanup_only and cancelled(ctx)) then table.insert(reason,"cancelled") end
        if problem and row.code == 0 then table.insert(reason,problem) end
        if disagreement then table.insert(reason,disagreement) end
        if not observed then table.insert(reason,"supervisor observation failed") end
        if row.cleanup_failed ~= false then table.insert(reason,"cleanup failure") end
        if request.observe_tree and row.accounting_complete ~= true then table.insert(reason,"incomplete lifetime process count") end
        if not request.observe_tree and (#row.remaining > 0 or row.held) then
            table.insert(reason,"unexpected remaining process or log handle")
        end
        if not job_confirmed then table.insert(reason,"Windows post-stop job empty unconfirmed") end
        if #reason > 0 then failure("Launch " .. table.concat(reason,", ")) end
        if closing then reject(ctx,closing,dir) end
        if binding then
            local valid = pcall(binding.terminal,row,status)
            if not valid then failure("Unconfirmed original client observation") end
        elseif row.simulated_crash ~= nil then
            failure("Unexpected simulated crash evidence")
        end
        if not request.logs_only then
            row.stdout = io.readfile(path.join(dir,"stdout.log"),{encoding="binary"})
            row.stderr = io.readfile(path.join(dir,"stderr.log"),{encoding="binary"})
        end
        attempt.substep = "complete"
        return row
    end
    return {poll=poll, child_exit=child_exit, log_status=log_status, cancel=stop, finish=finish, attempt=attempt,
            observe_client=binding and observe_client}
end

function run(ctx,request)
    return start(ctx,request).finish()
end
