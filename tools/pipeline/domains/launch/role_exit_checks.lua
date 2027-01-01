-- The two conditional exits are clocked deliberately on opposite sides of
-- start/observation callbacks. No native process or admission is acquired.
local function exercise(ctx,work,protocol,publication)
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local roles = import("tools.pipeline.domains.launch.live_roles",opts)
    local mode = protocol and "Protocol" or "RejoinVariant"
    local current = {root=ctx.root,work_dir=path.join(work,publication or mode),launch_record={},cancelled=ctx.cancelled}
    os.mkdir(current.work_dir)
    local input = {mode=mode,variant=not protocol and "concurrent-same-player" or nil,
        pins={ArtifactSha256={client=string.rep("A",64)}},incompatible=string.rep("B",64),verify=function() end}
    local target = protocol and "Incompatible" or "B"
    local stopped,observed,presented,issued = {},false,false,false
    local process = {}
    function process.start(_,request)
        local role = path.filename(request.dir)
        local pid = ({Host=1,A=2,B=3,BClean=4,Incompatible=5})[role]
        local capture = string.rep(tostring(pid),32)
        local attempt = {capture=capture,terminal_sha256=string.rep("c",64)}
        if request.lifecycle then
            local replacement = role == "BClean"
            attempt.lifetime = {schema=1,role=role,attempt=replacement and 2 or 1,pid=pid,capture=capture,
                                created=replacement and "2" or "1",exited=replacement and "4" or "3"}
        end
        os.mkdir(request.dir)
        local function running()
            data.write(path.join(request.dir,"running.json"),{schema=1,capture=capture,pid=pid})
        end
        if role ~= "Incompatible" then running() end
        local handle = {attempt=attempt}
        function handle.poll()
            if role == "Incompatible" and not stopped[role] then
                running()
                stopped[role] = true
            end
            return stopped[role] == true
        end
        function handle.child_exit()
            if stopped[role] then return {pid=pid,capture=capture,code=0} end
        end
        function handle.observe_client(event,owner)
            assert(role == target and owner == pid)
            if event == "before-replacement" then
                assert(not protocol and not issued)
                issued = true
            elseif event == "after-frame" then
                assert(not protocol and issued and presented and not stopped[role])
                stopped[role] = true
            else
                assert(event == "before-cleanup" and stopped[role])
                return false
            end
            return true
        end
        function handle.log_status()
            assert(not stopped[role])
            local pump = {IsFaulted=false,IsCanceled=false,IsCompleted=false}
            return {pump,pump}
        end
        function handle.finish()
            assert(stopped[role])
            if publication then
                attempt.closed,attempt.pid,attempt.terminal_sha256 = true,pid,attempt.terminal_sha256
                attempt.streams,attempt.exitSha256,attempt.startedAt,attempt.exitedAt = {},string.rep("e",64),1,2
            end
            return {pid=pid,code=0,lifetime=attempt.lifetime,cleanup_failed=false}
        end
        return handle
    end
    local function yes() return true end
    local provider = {images={client="ordinary"},incompatible="candidate",started=yes,complete=yes,
                      drain_workers=yes,release=yes}
    function provider.request(role,attempt)
        if role == "BClean" then assert(issued and attempt == 2) end
        if protocol and role == "B" then assert(observed and attempt == 2) end
        return {}
    end
    function provider.confirm_barrier(name,role,attempt,pid,capture)
        if name == "replacement-attempt" then presented = true end
        if name == "overlap-retired-old-generation" then assert(stopped.B,"Expected exit before authority") end
        return {role=role,attempt=attempt,pid=pid,capture=capture,name=name,sha256=string.rep("D",64)}
    end
    function provider.request_stop(role,kind)
        assert(role ~= target and kind == "Clean")
        stopped[role] = true
        return true
    end
    function provider.diagnostics(role)
        assert(role ~= target)
        if role == "Host" then return {"host_stop phase=requested","host_stop phase=complete"},{} end
        return {"client_leave phase=requested scope=local epoch=7 tick=42",
                "client_leave phase=disconnected scope=local epoch=7"},{},7
    end
    function provider.stopped(role,pid,kind,proof)
        if role == target then
            assert(kind == "ObservedExit" and proof.verdict == "observed-exit" and not observed)
            local life = proof.lifetime
            assert(pid == (protocol and 5 or 3) and proof.capture == string.rep(tostring(pid),32) and
                   proof.code == 0 and proof.terminalSha256 == string.rep("C",64) and not proof.crash and
                   life.schema == 1 and life.role == target and life.attempt == 1 and life.pid == pid and
                   life.capture == proof.capture and life.created == "1" and life.exited == "3",
                   "Unbound conditional exit evidence")
            observed = true
        end
        return true
    end
    function provider.execute(ops)
        ops.start("Host",1)
        ops.barrier("Host","host-ready")
        if protocol then
            ops.start("A",1)
            ops.barrier("A","a-exit")
            ops.start("Incompatible",1)
            ops.barrier("Incompatible","protocol-refusal")
            ops.stop("Incompatible","CleanIfRunning")
            ops.barrier("Host","protocol-host-after")
            ops.barrier("A","protocol-a-after")
            ops.start("B",2)
            ops.barrier("B","b-first-join")
            ops.stop("B","Clean")
            ops.stop("A","Clean")
        else
            ops.start("A",1)
            ops.barrier("A","variant-a-first-baseline")
            ops.start("B",1)
            ops.barrier("B","variant-original-first-baseline")
            ops.barrier("B","original-holds-after-entry")
            ops.start("BClean",2)
            ops.barrier("BClean","replacement-attempt")
            ops.barrier("Host","overlap-retired-old-generation")
            ops.barrier("BClean","replacement-first-baseline")
            ops.barrier("Host","single-generation-effect")
            ops.barrier("BClean","variant-replacement-final-recipient")
            ops.stop("B","CleanIfRunning")
            ops.stop("BClean","Clean")
            ops.stop("A","Clean")
        end
        ops.stop("Host","Clean")
        return true
    end
    if not publication then
        assert(roles.supervise(current,process,input,provider,os.mclock()+60000) and observed and current.launch_record.released,
               "Missing original exit and cleanup")
        return
    end
    -- To the point of publishing: supervise hands the closed collection to its
    -- caller, which writes it only after this returns. The real replacement
    -- window runs over a holder that always answers "same", so a change made
    -- inside the window passes it and only the closing check can refuse.
    local staged = path.join(current.work_dir,"staged.bin")
    io.writefile(staged,"checked",{encoding="binary"})
    local start = {common=true,seen={},holder={hold=function() end}}
    local e = {role_start=start}
    local window = import("tools.pipeline.domains.daybreak.rejoin_window",opts).open({
        confirm_role_start=function() end,
        end_role_start=function(env) env.role_start = nil end},e,"RejoinVariant")
    local handed,full = 0,0
    function provider.closed_collection() handed = handed+1;return {} end
    local function verify_input()
        window.verify(function() end,function()
            full = full+1
            assert(io.readfile(staged,{encoding="binary"}) == "checked","staged input changed before collection")
        end)
    end
    input.verify = verify_input
    local request,stopped_role = provider.request,provider.stopped
    function provider.request(role,attempt)
        local result = request(role,attempt)
        if role == "B" then
            window.hold({{"file",staged}},path.join(current.work_dir,"ticket"),function() end)
            verify_input()
            window.compare(function() start.compare = nil end)
        elseif role == "BClean" then
            window.arm()
            if publication == "refused-closing-check" then io.writefile(staged,"changed",{encoding="binary"}) end
            local before = full
            verify_input()
            assert(full == before,"armed window ran the complete check")
            window.disarm()
        end
        return result
    end
    function provider.stopped(role,...)
        if role == "BClean" then window.stopped(function() e.role_start = nil end) end
        return stopped_role(role,...)
    end
    local pcall = import("lib.lua.pcall",{anonymous=true})
    local ran,result,collection = pcall(roles.supervise,current,process,input,provider,os.mclock()+60000,true)
    assert(handed == 1 and current.launch_record.released,"publishing point not reached")
    if publication == "refused-closing-check" then
        assert(not ran and current.launch_record.primaryFailure,"a failed closing check returned a result")
    else
        assert(ran and result == true and data.is_object(collection),"unchanged session handed no collection")
    end
end

local function pending_leave(ctx)
    local status = import("tools.pipeline.domains.launch.status",{rootdir=ctx.root,anonymous=true})
    local requested = "client_leave phase=requested scope=pending_connection epoch=none tick=none"
    local disconnected = "client_leave phase=disconnected scope=pending_connection epoch=none"
    local failure, evidence = status.stop_failure("A","Clean",0,{requested,disconnected},{})
    assert(not failure and evidence.verdict == "client-pending-disconnect","Refused a quit before the baseline")
    failure, evidence = status.stop_failure("A","Clean",0,{requested,disconnected},{},7)
    assert(failure == "A leave request does not match the observed epoch" and not evidence,
           "Accepted a pending quit after a baseline")
    failure, evidence = status.stop_failure("A","Clean",0,
        {requested,"client_leave phase=disconnected scope=local epoch=7"},{})
    assert(failure == "A disconnect did not follow the matching leave request" and not evidence,
           "Accepted a mismatched pending disconnect")
end

local function clock_publication(ctx,work)
    local collection = import("tools.pipeline.domains.launch.collection",{rootdir=ctx.root,anonymous=true})
    local root = path.join(work,"clock-publication")
    os.mkdir(root)
    local stdout,stderr = path.join(root,"stdout.log"),path.join(root,"stderr.log")
    local trace = path.join(root,"A.trace.jsonl")
    io.writefile(stdout,"out\n",{encoding="binary"})
    io.writefile(stderr,"err\n",{encoding="binary"})
    io.writefile(trace,"trace\n",{encoding="binary"})
    io.writefile(trace..".clock.tsv","end\t0\n",{encoding="binary"})
    local row = {role="A",stdout=stdout,stderr=stderr,trace=trace,sourceFile=trace}
    local joined = {mode="Smoke",processes={row},workers={}}
    collection.publish_logs(root,joined)
    local leaf = "client-a.trace.jsonl.clock.tsv"
    local copied = path.join(root,"logs",leaf)
    assert(row.clock == leaf and os.isfile(copied) and
           joined.logSha256[leaf] == hash.sha256(trace..".clock.tsv"):upper() and
           joined.logSha256[leaf] == hash.sha256(copied):upper(),"Clock trace was not published and pinned")
end

function verify(ctx,work)
    clock_publication(ctx,work)
    pending_leave(ctx)
    exercise(ctx,work,true)
    exercise(ctx,work,false)
    exercise(ctx,work,false,"unchanged-publication")
    exercise(ctx,work,false,"refused-closing-check")
end
