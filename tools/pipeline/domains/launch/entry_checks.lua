local pcall = import("lib.lua.pcall", {anonymous=true})

local function refused(message, action)
    local ok, err = pcall(action)
    assert(not ok and tostring(err):find(message, 1, true), "missing refusal: " .. message)
end

local function deadline(ctx, status, spec)
    local function attempt(elapsed, expired)
        local launch = {substep = "open-logs"}
        local now, starts, reads = spec.preparedAt, 0, 0
        status.start_deadline(launch, now, spec.limit)
        assert(launch.substep == "open-logs" and not launch.reason, "unexpired launch changed")
        -- Time passes while the caller prepares the command and streams.
        now = elapsed
        local function start()
            return status.start_checked(launch, function()
                reads = reads + 1
                return now
            end, spec.limit, function()
                starts = starts + 1
                assert(launch.substep == spec.launchStep, "wrong native start substep")
                return "started"
            end)
        end
        if expired then
            refused("Session deadline expired", start)
            assert(starts == 0 and launch.substep == spec.step and launch.reason == spec.reason,
                   "expired launch started or lost its cause")
        else
            assert(start() == "started" and starts == 1 and not launch.reason, "unexpired start was lost")
        end
        assert(reads == 1, "missing final clock observation")
    end
    assert(#spec.refuse == 2 and spec.refuse[1] == spec.limit and spec.refuse[2] > spec.limit,
           "missing deadline boundary controls")
    attempt(spec.allow, false)
    for _, elapsed in ipairs(spec.refuse) do attempt(elapsed, true) end
    -- As in the original regression, also check the real caller. Isolated
    -- clock samples cannot catch a removed or displaced pre-spawn guard.
    local source = io.readfile(path.join(ctx.root, "tools/pipeline/domains/launch/process.lua"))
    local guard = "if%s+request%.deadline%s+then%s+lifecycle%.start_deadline%(" ..
                  "%s*attempt%s*,%s*os%.mclock%s*%(%s*%)%s*,%s*request%.deadline%s*%)%s*end%s*" ..
                  "local%s+[%w_]+%s*=%s*pcall%(%s*function%s*%(%s*%)%s*[%w_]+%s*=%s*process%.openv%s*%("
    assert(source:match(guard), "deadline guard must immediately precede the native supervisor start")
end

local function streams(ctx,spec)
    local modules = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",modules)
    local capture = import("tools.pipeline.domains.launch.streams",modules)
    local function sample()
        return {schema=1,pid=spec.pid,capture=spec.capture,elapsed_ms=10,sequence=2,final=false,
                streams={{name="stdout",state="open",bytes=8},{name="stderr",state="open",bytes=0}}}
    end
    local inspect = capture.tracker(data,spec.capture)
    assert(#inspect(sample(),spec.pid,10,false) == 2,"Missing initial stream observations")
    assert(#inspect(sample(),spec.pid,50,false) == 2,"Stable current snapshot refused")
    local function reject(message,change,now)
        local item = sample()
        change(item)
        refused(message,function() inspect(item,spec.pid,now or 50,item.final) end)
    end
    reject("Invalid stream observation",function(s) s.capture = "other" end)
    reject("Invalid stream observation",function(s) s.pid = spec.pid + 1 end)
    reject("Invalid stream observation",function(s) s.streams[2] = nil end)
    reject("Invalid stream identity",function(s) s.streams[2].name = "stdout" end)
    reject("Invalid stream identity",function(s) s.streams[1].state = "unknown" end)
    reject("Stale stream",function() end,3011)
    reject("Regressed stream observation",function(s) s.sequence = 1 end)
    reject("Regressed stream bytes",function(s) s.sequence = 3; s.streams[1].bytes = 7 end)
    reject("Changed closed or reused",function(s) s.streams[2].bytes = 4 end)
    for _,state in ipairs({"faulted","flushing","open"}) do
        reject("Child logs did not drain",function(s)
            s.sequence,s.final,s.streams[1].state,s.streams[2].state = 3,true,"closed",state
        end)
    end
    local done = sample()
    done.sequence,done.final,done.streams[1].state,done.streams[2].state = 3,true,"closed","closed"
    assert(#inspect(done,spec.pid,50,true) == 2,"Valid terminal stream observation refused")
    refused("Regressed stream observation",function() inspect(done,spec.pid,50,true) end)
end

local function active(ctx,status, spec)
    streams(ctx,spec)
    assert(#spec.roles == 7 and #spec.codes == 3 and #spec.invalid == 5 and #spec.pumps == 3,
           "missing early-exit controls")
    local good, faulted, cancelled = spec.pumps[1], spec.pumps[2], spec.pumps[3]
    for _, role in ipairs(spec.roles) do
        local running = {HasExited = false}
        assert(not status.active_failure(role, running, {good, good}), "healthy role was rejected")
        for _, code in ipairs(spec.codes) do
            local child = {HasExited = true, ExitCode = code}
            local failure = status.active_failure(role, child, {faulted})
            assert(failure == role .. " exited early with code " .. tostring(code) and
                   status.role_failure(failure) == failure, "early role exit was lost or masked")
        end
        for _, pumps in ipairs({{faulted, good}, {good, cancelled}, {good, spec.closed}}) do
            local failure = status.active_failure(role, running, pumps)
            assert(failure == role .. " log capture failed" and status.role_failure(failure) == failure,
                   "capture failure lost")
        end
    end
    for _, message in ipairs(spec.invalid) do assert(not status.role_failure(message), "unbounded role diagnostic") end
end

local function stops(status, spec)
    assert(#spec.refusals == 11 and #spec.roles == 7, "missing stop controls")
    for _, reason in ipairs(spec.refusals) do
        local message = "BClean " .. reason
        assert(status.role_failure(message) == message and not status.role_failure(message .. " extra"), "wrong reason filter")
    end
    local function reject(role, mode, code, output, errors, epoch, expected)
        local failure, evidence = status.stop_failure(role, mode, code, output, errors, epoch)
        assert(failure == expected and not evidence, "incorrect stop refusal for " .. role)
        if expected ~= spec.clean.Host.invalid then assert(status.role_failure(failure), "lost stop diagnostic") end
    end
    for _, role in ipairs(spec.roles) do
        local expected = spec.clean[role] or spec.clean.client
        local lines = expected.output
        local ordinary = role .. " did not finish its ordinary stop"
        reject(role, "Clean", spec.nonzero, {}, {}, spec.epoch, ordinary)
        reject(role, "Clean", 0, lines, {"stop failed"}, spec.epoch, ordinary)
        local failure, proof = status.stop_failure(role, "Clean", 0, lines, {}, spec.epoch)
        assert(not failure and proof.verdict == expected.verdict, "incorrect clean verdict for " .. role)
        if role == "Host" then
            reject(role, "Clean", 0, {}, {}, nil, expected.invalid)
            reject(role, "Clean", 0, {lines[2], lines[1]}, {}, nil, expected.invalid)
        elseif role == "Blank" or role == "Incompatible" then
            local missing = role .. " local exit diagnostic missing or ambiguous"
            reject(role, "Clean", 0, {}, {}, nil, missing)
            reject(role, "Clean", 0, {lines[1], lines[1]}, {}, nil, missing)
        else
            assert(proof.epoch == spec.epoch and proof.requestedTick == expected.tick and
                   proof.hostRetirement == expected.retirement, "incorrect client leave evidence")
            local mismatch = role .. " leave request does not match the observed epoch"
            reject(role, "Clean", 0, lines, {}, nil, mismatch)
            reject(role, "Clean", 0, lines, {}, spec.epoch + 1, mismatch)
            reject(role, "Clean", 0, {expected.wrongTick, lines[2]}, {}, spec.epoch, mismatch)
            reject(role, "Clean", 0, {lines[1], expected.wrongDisconnect}, {}, spec.epoch,
                   role .. " disconnect did not follow the matching leave request")
        end
    end
    local crash = "B did not produce a distinct crash exit"
    reject("B", "Crash", 0, {}, {}, spec.epoch, crash)
    reject("B", "Crash", spec.nonzero, spec.clean.client.output, {}, spec.epoch, crash)
    reject("B", "Crash", spec.nonzero, {}, {"stop failed"}, spec.epoch, crash)
    for _,invalid in ipairs({{error="stop failed"},{[2]="stop failed"},{false}}) do
        refused("missing stop diagnostics",function() status.stop_failure("B","Crash",spec.nonzero,{},invalid,spec.epoch) end)
        refused("missing stop diagnostics",function() status.stop_failure("B","Crash",spec.nonzero,invalid,{},spec.epoch) end)
    end
    local failure, proof = status.stop_failure("B", "Crash", spec.nonzero, {}, {}, spec.epoch)
    assert(not failure and proof.verdict == spec.crashVerdict and proof.epoch == spec.epoch, "distinct crash exit lost")
end

local function original_input(ctx, status, spec, work)
    local data = import("tools.pipeline.core.data", {rootdir=ctx.root, anonymous=true})
    local file, other = path.join(work, "input.txt"), path.join(work, "substitute.txt")
    io.writefile(file, spec.script)
    io.writefile(other, spec.script)
    local input = {Action="Start", Role=spec.participant, Attempt=spec.attempt,
                   Script=file, ScriptSha256=hash.sha256(file):upper()}
    local step = status.h11_start({{Action="Start", Role=spec.otherParticipant, Attempt=1}, input})
    assert(step ~= input, "materialized step aliases the original input")
    local source = path.join(work, "materialized-plan.json")
    data.write(source, {Mode="H11", Steps={{Action="Start", Role="Host", Attempt=1}, step},
                        ScriptSha256=input.ScriptSha256})
    -- The collection launches the stock input, independently of the serialized projection.
    local launched
    local function start(role, attempt, script, digest)
        launched = {Role=role, Attempt=attempt, Script=script, ScriptSha256=digest}
    end
    start(input.Role, input.Attempt, input.Script, input.ScriptSha256)
    local queued = status.script_argument({"client","--script",file})
    local script,checked_sha256 = status.script_guard(input.Role,input.Attempt,queued,launched)
    assert(checked_sha256 == input.ScriptSha256 and script() == checked_sha256,
           "Original and rechecked script digests differ")
    local passive_guard,passive_sha256 = status.script_guard(spec.otherParticipant,1,nil,nil)
    assert(passive_guard == nil and passive_sha256 == nil,"Reported a checked digest for an absent script")
    launched.Script = other
    refused("Wrong original client script",function()
        status.script_guard(input.Role,input.Attempt,queued,launched)
    end)
    launched.Script = file
    local plan = data.read(source)
    local function check() return status.check_h11(plan, hash.sha256, launched, spec.scope) end
    assert(check() == plan.Steps[2], "wrong original client input")
    refused(spec.scopeReason, function() status.check_h11(plan, hash.sha256, launched, spec.otherScope) end)
    table.insert(plan.Steps, step)
    refused(spec.identityReason, check)
    table.remove(plan.Steps)
    local original = plan.Steps[2]
    original.Script = nil
    refused(spec.changedReason, check)
    original.Script = other
    refused(spec.changedReason, check)
    original.Script = file
    launched.Role = spec.otherParticipant
    refused(spec.changedReason, check)
    launched.Role = spec.participant
    launched.Attempt = spec.attempt + 1
    refused(spec.changedReason, check)
    launched.Attempt = spec.attempt
    launched.ScriptSha256 = string.rep("0", 64)
    refused(spec.changedReason, check)
    launched.ScriptSha256 = input.ScriptSha256
    plan.ScriptSha256 = nil
    refused(spec.changedReason, check)
    plan.ScriptSha256 = input.ScriptSha256
    assert(check() == original, "input not restored before the mutation control")
    io.writefile(file, spec.changed)
    refused("Original client script changed",script)
    refused(spec.changedReason, check)
end

local function refused_role_identity(ctx, spec, work)
    local live = import("tools.pipeline.domains.launch.live_roles", {rootdir=ctx.root,anonymous=true})
    local server = path.join(work,"server.fixture")
    io.writefile(server,spec.content)
    local checked = hash.sha256(server):upper()
    for _, sample in ipairs(spec.samples) do
        local row, drained, released, observed = {}, 0, 0, 0
        local session = {root=ctx.root,work_dir=work,cancelled=ctx.cancelled,launch_record={processes={}}}
        local process = {start=function(_, request)
            table.insert(session.launch_record.processes,row)
            refused(sample.refusal,function() request.verify(request.argv[1],nil,row) end)
            observed = observed + 1
            raise("no native handle returned")
        end}
        local provider = {
            images={server=server,worker=path.join(work,"missing","worker.fixture")},
            request=function(role,attempt)
                assert(role=="Host" and attempt==1,"unexpected original request")
                return {argv={server},cwd=work}
            end,
            execute=function(ops) ops.start("Host",1) end,
            drain_workers=function() drained=drained+1; return true end,
            release=function() released=released+1; return true end
        }
        local input = {mode="EarlyMovement",verify=function() end,
            pins={ArtifactSha256={server=sample.checked and checked or string.rep("0",64)}}}
        refused("Session failed during verify-role-image",function()
            live.supervise(session,process,input,provider,os.mclock()+10000)
        end)
        assert(observed==1 and drained==1 and released==1 and #session.launch_record.processes==1,
               "wrong attempt or release count")
        assert(row.checkedImageSha256==(sample.checked and checked or nil) and
               row.checkedRole==(sample.checked and "Host" or nil) and
               row.checkedAttempt==(sample.checked and 1 or nil), "incorrect checked identity")
        assert(row.role==nil and row.attempt==nil and row.pid==nil and row.runningSha256==nil and
               row.checkedScriptSha256==nil, "a refused attempt claimed a launched role or script")
    end
end

-- Exercise the original verifier and receipt join with case-owned bytes and inert build inputs.
local function ordinary_client_verification(ctx, spec, work)
    local live = import("tools.pipeline.domains.launch.live_roles", {rootdir=ctx.root,anonymous=true})
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local function digest(file) return hash.sha256(file):upper() end
    local pin, other = string.rep("A",64), string.rep("B",64)
    for _, sample in ipairs(spec.clientSamples) do
        local folder = path.join(work,sample.mode)
        local client_dir = path.join(folder,"live","client")
        os.mkdir(client_dir)
        local image = path.join(client_dir,"wreckshop.exe")
        local receipt, sibling = image .. ".build.json", path.join(client_dir,"wreckshop-private-files.exe")
        io.writefile(image,spec.content)
        io.writefile(sibling,"inert sibling")
        local checked = digest(image)
        local helper = {file=path.filename(sibling),target="fixture-target",sha256=pin,
            inputsSha256=pin,manifestSha256=pin,lockSha256=pin,compilerSha256=pin,linkerSha256=pin}
        data.write(receipt,{role="client",trial=false,target=helper.target,features="default",
            program=sample.mode == "verifier" and other or checked,inputsSha256=pin,privateHelper=helper})
        local receipt_pin = digest(receipt)
        local row, image_reads, receipt_reads, confirmations = {}, 0, 0, 0
        local drained, released, observed = 0, 0, 0
        local deadline = os.mclock()+10000
        local session = {root=ctx.root,work_dir=folder,cancelled=ctx.cancelled,launch_record={processes={}}}
        local environment = {output=folder,temp=folder,host="windows",exe_suffix=".exe",
            target_triple=helper.target,git="inert-git",rustc="inert-rustc",linker="inert-linker"}
        environment.files = {
            file_hash=function(file)
                if file == image then image_reads=image_reads+1; return digest(file) end
                if file == receipt then
                    receipt_reads=receipt_reads+1
                    local current = digest(file)
                    if sample.mode == "changed-receipt" and receipt_reads == 2 then
                        io.writefile(file,"{}\n")
                    end
                    return current
                end
                return pin
            end,
            snapshot=function()
                local project = "tools/pipeline/domains/daybreak/native/"
                return {[project.."Cargo.toml"]=pin,[project.."Cargo.lock"]=pin,[project.."src/main.rs"]=pin}
            end,
            fingerprint=function() return pin end
        }
        environment.invoke=function(_, program, args, options)
            assert(program == "inert-git" and path.directory(options.stdout) == folder,"Unexpected fixture process")
            io.writefile(options.stdout,args[4] == "ls-files" and args[5] == "-s" and "fixture index" or "")
        end
        local server = path.join(folder,"inert-host")
        local host_dir = path.join(folder,"Host")
        local capture = string.rep("a",32)
        local envs = {WRECKSHOP_PRIVATE_HELPER_SHA256=pin}
        local process = {
            environment=function() return environment end,
            start=function(_, request)
                assert(request.deadline == deadline,"Original role deadline changed")
                if request.dir == host_dir then
                    os.mkdir(host_dir)
                    data.write(path.join(host_dir,"running.json"),{schema=1,pid=93,capture=capture})
                    return {attempt={capture=capture},poll=function() return false end,child_exit=function() end,
                        log_status=function()
                            return {
                                {IsFaulted=false,IsCanceled=false,IsCompleted=false},
                                {IsFaulted=false,IsCanceled=false,IsCompleted=false}
                            }
                        end,
                        cancel=function() end,finish=function() return {pid=93,cleanup_failed=false} end}
                end
                table.insert(session.launch_record.processes,row)
                assert(request.argv[1] == image,"Expected the ordinary client verification")
                if sample.refusal then refused(sample.refusal,function() request.verify(image,nil,row) end)
                else request.verify(image,nil,row) end
                observed = observed + 1
                raise("no native handle returned")
            end
        }
        local provider = {
            images={server=server,client=image,worker=path.join(folder,"missing","worker.fixture")},
            request=function(role,attempt)
                assert((role=="Host" or role=="A") and attempt==1,"unexpected original request")
                return {argv={role=="Host" and server or image},cwd=folder,envs=envs}
            end,
            started=function(role,attempt,pid)
                return role=="Host" and attempt==1 and pid==93
            end,
            confirm_start=function(role,attempt)
                assert(role=="A" and attempt==1,"unexpected confirmation")
                confirmations=confirmations+1
                return true
            end,
            execute=function(ops) ops.start("Host",1);ops.start("A",1) end,
            drain_workers=function() drained=drained+1; return true end,
            release=function() released=released+1; return true end
        }
        local input = {mode="EarlyMovement",verify=function() end,
            pins={ArtifactSha256={server=checked,client=sample.mode=="program-pin" and other or checked},
                PrivateHelperSha256=pin,RoleBuildSha256={client=receipt_pin}}}
        refused("Session failed during verify-role-image",function()
            live.supervise(session,process,input,provider,deadline,true)
        end)
        assert(observed==1 and drained==1 and released==1 and #session.launch_record.processes==1,
               "wrong attempt or release count")
        local timing = session.launch_record.earlyStartup
        assert(timing.deadlineMs == deadline and image_reads == sample.imageReads and
               confirmations == (sample.checked and 1 or 0),"Wrong role verification count or deadline")
        if sample.imageReads > 0 then
            assert(type(timing.firstClientPackageCheckEnteredMs)=="number" and
                   timing.firstClientPackageCheckEnteredMs>=timing.firstClientRequestedMs and
                   (sample.checked and type(timing.firstClientPackageCheckReturnedMs)=="number" and
                    timing.firstClientPackageCheckReturnedMs>=timing.firstClientPackageCheckEnteredMs or
                    not sample.checked and timing.firstClientPackageCheckReturnedMs==nil),
                   "Wrong client package verification boundary")
        end
        assert(row.checkedImageSha256==(sample.checked and checked or nil) and
               row.checkedRole==(sample.checked and "A" or nil) and
               row.checkedAttempt==(sample.checked and 1 or nil), "incorrect checked identity")
        assert(row.role==nil and row.attempt==nil and row.pid==nil and row.runningSha256==nil and
               row.checkedScriptSha256==nil, "a refused attempt claimed a launched role or script")
    end
    local source = assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/launch/live_roles.lua")))
    local _, direct_checks = source:gsub("hash%.sha256%(image%)","")
    assert(direct_checks == 1 and
           source:match('if role == "Host" or role == "Incompatible" then%s+local checked_image = hash%.sha256%(image%)'),
           "Ordinary verification hashes the full role a second time")
end

function check(ctx, row, spec, work)
    local status = import("tools.pipeline.domains.launch.status",{rootdir=ctx.root,anonymous=true})
    if row.id == "xmake-native-status" then
        local modules = {rootdir=ctx.root, anonymous=true}
        local data = import("tools.pipeline.core.data",modules)
        local outcome = import("tools.pipeline.domains.launch.outcome",modules)
        for _, cmd in ipairs(spec.routes) do
            assert(not outcome.accepted(cmd,nil,data) and not outcome.accepted(cmd,{},data) and
                   not outcome.accepted(cmd,false,data) and not outcome.accepted(cmd,{result="pass",exitCode=7},data),
                   "Missing or failed command result accepted for " .. cmd)
        end
        assert(#spec.routes == 6 and outcome.accepted("run",true,data) and
            outcome.accepted("run",{result="pass",exitCode=0},data) and
            not outcome.accepted("run",{result="pass"},data), "Unconfirmed command status")
        local id = {Schema=1,TickHz=60,ProtocolSha256=string.rep("A",64)}
        assert(outcome.accepted("live-project-identity",id,data) and
            not outcome.accepted("live-stage",id,data) and not outcome.accepted("live-stage",true,data),
            "Wrong public payload accepted")
        id.ProtocolSha256 = spec.malformed
        assert(not outcome.accepted("live-project-identity",id,data), "Invalid identity accepted")
        assert(#spec.samples == 7, "missing status controls")
        for _, sample in ipairs(spec.samples) do
            assert(status.native_failure(sample.outer,sample.inner,sample.refusal) == sample.reason, "inner native status lost")
        end
    elseif row.id == "expired-role-start" then
        deadline(ctx, status, spec)
    elseif row.id == "role-exit-and-log-failure" then
        active(ctx, status, spec)
    elseif row.id == "clean-and-crash-stop-refusals" then
        stops(status, spec)
        local rejoin = import("tools.pipeline.domains.launch.rejoin",{rootdir=ctx.root,anonymous=true})
        for _, variant in ipairs({"crash-rejoin-inside-timeout","crash-rejoin-moving-owner"}) do
            assert(rejoin.requires_exit_clock(variant,"B",1), "Missing original B exit clock scope")
            assert(not rejoin.requires_exit_clock(variant,"A",1) and not rejoin.requires_exit_clock(variant,"BClean",2)
                and not rejoin.requires_exit_clock(variant,"B",2), "Unexpected exit clock scope")
        end
        assert(not rejoin.requires_exit_clock("concurrent-same-player","B",1), "Unexpected concurrent exit clock")
        local opts = {rootdir=ctx.root,anonymous=true}
        local identity = import("tools.pipeline.domains.gameplay.session.identity",opts)
        local data = identity.codec(path.join(ctx.root,"tools/pipeline/domains/gameplay"),
            import("tools.pipeline.core.data",opts))
        local dir = path.join(work,"B")
        local file = path.join(dir,"exit.json")
        os.mkdir(dir)
        local raw = [[{"schema":1,"pid":61,"capture":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","code":1,"birthId":"100","exitTime":"200","startedAt":"2026-12-30T00:00:00.0000000Z","exitedAt":"2026-12-30T00:00:01.0000000Z","exitObservedQpc":9007199254740993,"exitQpcHz":10000000}]]
        io.writefile(file,raw,{encoding="binary"})
        local old = data.decode(raw,"synthetic original B exit")
        old.role,old.attempt,old.stop,old.closed,old.exit = "B",1,"Crash",true,old.code
        old.exitSha256 = hash.sha256(file):upper()
        local function verify() rejoin.verify_original_exit(work,old,data) end
        verify()
        for _, sample in ipairs({{"pid",62},{"capture",string.rep("b",32)},{"exitQpcHz",9999999}}) do
            local field = sample[1]
            local saved = old[field]
            old[field] = sample[2]
            refused("Original B exit clock proof changed",verify)
            old[field] = saved
        end
        local qpc = old.exitObservedQpc
        old.exitObservedQpc = "9007199254740993"
        refused("Missing original B exit clock proof",verify)
        old.exitObservedQpc = qpc
        io.writefile(file,raw .. "\n",{encoding="binary"})
        refused("gameplay evidence differs from independent pin",verify)
    elseif row.id == "launch-failure-category" then
        assert(#spec.samples == 5, "missing category controls")
        for _, sample in ipairs(spec.samples) do
            local result = status.start_category(sample[1],sample[2],2)
            assert(result.kind == sample[3] and result.osErrorCode == (sample[3] == "native-os-error" and 2 or nil),
                "wrong public launch failure")
        end
    elseif row.id == "h11-client-input-recheck" then
        original_input(ctx, status, spec, work)
    elseif row.id == "refused-role-checked-identity" then
        refused_role_identity(ctx,spec,work)
        ordinary_client_verification(ctx,spec,work)
    else raise("unknown entry fixture") end
    return true
end
