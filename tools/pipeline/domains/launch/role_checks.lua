-- Exercise the real public session controller with inert handles only.
local pcall = import("lib.lua.pcall",{anonymous=true})

local function exercise(ctx,spec,work,mode)
    local early = mode == "early"
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local roles = import("tools.pipeline.domains.launch.live_roles",opts)
    local cancelled, order, count = false, {}, 0
    local folder = path.join(work,mode)
    os.mkdir(folder)
    local current = {root=ctx.root,work_dir=folder,launch_record={phase="fixture"},
        cancelled=function() return cancelled or ctx.cancelled() end}
    local input = {mode="EarlyMovement",pins={ArtifactSha256={}},verify=function() end}
    local process = {}
    function process.start(_,request)
        local role = path.filename(request.dir)
        local pid = role == "Host" and 1 or 2
        assert(request.stream_status == true, "Missing live stream request")
        os.mkdir(request.dir)
        data.write(path.join(request.dir,"running.json"),{schema=1,pid=pid})
        local streams = import("tools.pipeline.domains.launch.streams",opts)
        local observe = streams.monitor(data,role,request.dir,os.mclock())
        io.writefile(path.join(request.dir,"stdout.log"),"")
        if mode ~= "lost-log" then io.writefile(path.join(request.dir,"stderr.log"),"") end
        if mode ~= "missing" then
            data.write(path.join(request.dir,"streams.json"),{schema=1,capture=role,pid=pid,sequence=1,
                       elapsed_ms=0,final=false,streams=spec.streams})
        end
        local attempt = {}
        return {
            attempt=attempt, poll=function() return false end,
            log_status=observe,
            child_exit=function() if early then return {pid=pid,code=17} end end,
            cancel=function()
                table.insert(order,"signal-" .. role)
                if role == "A" then raise("synthetic cancel write failure") end
            end,
            finish=function(cleanup)
                table.insert(order,"close-" .. role)
                if early then
                    attempt.pid,attempt.code,attempt.closed,attempt.cleanup_failed = pid,17,false,true
                    current.launch_failure = "supervisor cleanup failed"
                    raise("synthetic close failure")
                end
                assert(cleanup == true,"expected bounded cleanup")
                return {pid=pid,cleanup_failed=false}
            end
        }
    end
    local provider = {
        images={},request=function() return {} end,
        started=function(role,attempt,pid,dir)
            assert(#order == 0 and role == (count == 0 and "Host" or "A") and attempt == 1 and
                   pid == count+1 and dir == path.join(folder,role), "Wrong original acquisition")
            count = count+1
            return true
        end,
        execute=function(controller)
            controller.start("Host",1)
            controller.start("A",1)
            cancelled = true
            controller.check()
        end,
        drain_workers=function() table.insert(order,"workers"); return true end,
        release=function() table.insert(order,"release"); return true end
    }
    local ok = pcall(roles.supervise,current,process,input,provider,os.mclock()+60000)
    local released = mode == "missing" or mode == "lost-log"
    local record = current.launch_record
    assert(not ok and record.released == released,"missing controller failure or finalization")
    assert(count == (mode == "cancel" and 2 or 1),"original acquisition lost or repeated before failure")
    if early then
        assert(record.primaryFailure.reason == spec.early and
               current.launch_failure == spec.early .. "; Role cleanup unresolved for Host" and
               #record.cleaned == 0 and table.concat(order,",") == "close-Host,workers,release",
               "early child exit or unresolved cleanup obscured")
    elseif mode == "missing" or mode == "lost-log" then
        assert(record.primaryFailure.reason == "Host log capture failed" and
               current.launch_failure == record.primaryFailure.reason and table.concat(record.cleaned,",") == "Host" and
               table.concat(order,",") == "signal-Host,close-Host,workers,release",
               "missing log failure or Host cleanup")
    else
        assert(record.primaryFailure.reason == "Live session cancelled" and current.launch_failure == spec.cancel and
               table.concat(order,",") == table.concat(spec.order,",") and table.concat(record.cleaned,",") == "Host",
               "cleanup order or primary cancellation differs")
    end
end

local function crash_evidence(ctx,work)
    local control = import("tools.pipeline.domains.launch.client_control",{rootdir=ctx.root,anonymous=true})
    local capture,token = string.rep("a",32),string.rep("b",32)
    local proof = {schema=1,event="crash",role="B",attempt=1,pid=7,capture=capture,request=token,code=0x57534352}
    local row = {pid=7,code=proof.code,simulated_crash=proof,cancelled=false,timed_out=false,
                 cleanup_failed=false,accounting_complete=true,held=false,remaining={}}
    local function confirm(outer)
        return control.confirm_crash(row,outer,capture,7,"B",1,token)
    end
    assert(confirm(1) == proof and not pcall(confirm,0),"Supervisor crash status differs")
    for key,value in pairs({pid=8,code=1,cancelled=true,timed_out=true,cleanup_failed=true,
                            accounting_complete=false,held=true,remaining={"child"},simulated_crash=false}) do
        local saved = row[key]
        row[key] = value
        assert(not pcall(confirm,1),"Invalid crash terminal accepted for " .. key)
        row[key] = saved
    end
    for key,value in pairs({pid=8,role="Host",attempt=2,capture=token,request=capture,code=1,event="cancel"}) do
        local saved = proof[key]
        proof[key] = value
        assert(not pcall(confirm,1),"Unbound crash evidence accepted for " .. key)
        proof[key] = saved
    end
    assert(control.earlier("132450000000000001","132450000000000002") and
           not control.earlier("132450000000000002","132450000000000001") and
           not control.earlier("123","123"),"Original process times lost precision")
    -- Exercise the sandbox writer with an inert case directory and no supervisor.
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local dir,record = path.join(work,"B"),{role="B",attempt=1}
    os.mkdir(dir)
    data.write(path.join(dir,"running.json"),{schema=1,capture=capture,pid=7})
    local binding = control.bind({command="live-session",work_dir=work},
        {dir=dir,lifecycle="live-crash-original",deadline=1,verify=function() end,
         allow_failure=true,logs_only=true,stream_status=true},record,data,capture)
    local function issue()
        return binding.request("crash",7,function() return false end,function() end,
            function() assert(ctx.cancelled() == false) end)
    end
    assert(issue() and io.readfile(path.join(dir,"crash.request"),{encoding="binary"}) ==
           capture .. ":" .. record.crash_request and not pcall(issue),"Missing or repeated original request")
    row.lifetime = {schema=1,capture=capture,pid=7,role="B",attempt=1,created="1",exited="2"}
    assert(not pcall(binding.terminal,row,1),"Unrelated request supplied crash evidence")
    proof.request = record.crash_request
    binding.terminal(row,1)
end

local function boundaries(ctx)
    local order = import("tools.pipeline.domains.launch.role_order",{rootdir=ctx.root,anonymous=true})
    local function begin(mode,variant)
        local take,done = order.bind({mode=mode,variant=variant})
        local function act(kind,role,value)
            return take(kind,role,value,function(_,_,channel) return channel end)
        end
        act("start","Host",1)
        act("barrier","Host","host-ready")
        return act,done
    end
    local full = begin("Full")
    assert(not pcall(full,"start","A",1),"Full skipped Blank")
    local function before_crash()
        local act,done = begin("Full")
        act("start","Blank",1)
        act("barrier","Blank","blank-menu-camera")
        act("stop","Blank","Clean")
        act("start","A",1)
        act("barrier","A","a-exit")
        act("start","B",1)
        act("barrier","B","b-first-join")
        act("barrier","Host","fresh-worker-control")
        act("stop","B","Clean")
        act("barrier","Host","b-clean-away")
        assert(act("start","BClean",2) == "live-crash-second")
        act("barrier","BClean","b-clean-rejoin")
        return act,done
    end
    local skipped,completed = before_crash()
    assert(not pcall(skipped,"stop","BClean","Crash") and not completed(),
           "Full crash skipped the original Host checkpoint")
    local selected,finished = before_crash()
    selected("barrier","Host","b-holds-before-crash")
    selected("stop","BClean","Crash")
    selected("barrier","Host","b-crash-away")
    selected("start","BCrash",3)
    selected("barrier","BCrash","b-crash-rejoin")
    selected("stop","BCrash","Clean")
    selected("stop","A","Clean")
    selected("stop","Host","Clean")
    assert(finished(),"Full replacement order incomplete")
    for _,mode in ipairs({"EarlyMovement","OfflineLocal","LaneLimit","H11"}) do
        local take,done = order.bind({mode=mode})
        local function clean(_,_,channel) assert(not channel,"Unexpected live client channel") end
        take("start","Host",1,clean)
        take("start","A",1,clean)
        if mode ~= "H11" then
            take("start","B",1,clean)
            take("stop","B","Clean",clean)
        end
        take("stop","A","Clean",clean)
        take("stop","Host","Clean",clean)
        assert(done(),"Incomplete clean role order")
    end
    local function inside_timeout(variant)
        local act,done = begin("RejoinVariant",variant or "crash-rejoin-inside-timeout")
        assert(act("start","A",1) == nil,"Original A needs ordinary launch")
        return act,done
    end
    local missing_a,missing_a_done = begin("RejoinVariant","crash-rejoin-inside-timeout")
    assert(not pcall(missing_a,"start","B",1) and not missing_a_done(),"Crash variant skipped original A")
    local missing_baseline,missing_baseline_done = inside_timeout()
    assert(not pcall(missing_baseline,"start","B",1) and not missing_baseline_done(),"Original A baseline skipped")
    local function replacement(variant)
        local act,done = inside_timeout(variant)
        act("barrier","A","variant-a-first-baseline")
        assert(act("start","B",1) == "live-crash-original")
        act("barrier","B","variant-original-first-baseline")
        act("barrier","B","original-holds-after-entry")
        act("stop","B","Crash")
        assert(act("start","BClean",2) == "live-replacement")
        return act,done
    end
    local early,early_done = replacement()
    assert(not pcall(early,"stop","A","Clean") and not early_done(),"Original A left before replacement")
    local no_frame,no_frame_done = replacement()
    assert(not pcall(no_frame,"barrier","Host","replacement-retired-old-peer-before-timeout")
        and not no_frame_done(),"Replacement skipped presentation")
    local function through_replacement(variant)
        local act,done = replacement(variant)
        act("barrier","BClean","replacement-attempt")
        act("barrier","Host","replacement-retired-old-peer-before-timeout")
        act("barrier","BClean","replacement-first-baseline")
        act("barrier","BClean","replacement-moves-once")
        act("stop","BClean","Clean")
        return act,done
    end
    local no_exit,no_exit_done = through_replacement()
    assert(not pcall(no_exit,"stop","Host","Clean") and not no_exit_done(),"Original A exit skipped")
    local crash,crash_done = through_replacement()
    crash("stop","A","Clean")
    crash("stop","Host","Clean")
    assert(crash_done(),"Inside-timeout replacement order incomplete")
    local moving_variant = "crash-rejoin-moving-owner"
    local moving,moving_done = through_replacement(moving_variant)
    moving("stop","A","Clean")
    moving("stop","Host","Clean")
    assert(moving_done(),"Moving-owner replacement order incomplete")
    local inputs = import("tools.pipeline.domains.launch.rejoin",{rootdir=ctx.root,anonymous=true})
    local moving_inputs = {ProofId=moving_variant}
    inputs.script(moving_inputs,"B",1)
    assert(not pcall(inputs.script,{ProofId=moving_variant},"B",1,"unexpected"),
        "Moving-owner accepted scripted original B")
    assert(not pcall(inputs.script,moving_inputs,"A",1),"Moving-owner accepted unscripted original A")

    local overlap,overlap_done = begin("RejoinVariant","concurrent-same-player")
    assert(overlap("start","B",1) == "live-overlap")
    overlap("barrier","B","variant-original-first-baseline")
    overlap("barrier","B","original-holds-after-entry")
    assert(overlap("start","BClean",2) == "live-replacement")
    assert(not pcall(overlap,"barrier","Host","overlap-retired-old-generation") and not overlap_done(),
        "Replacement skipped presentation")
    local protocol,done = begin("Protocol")
    protocol("start","A",1)
    protocol("barrier","A","a-exit")
    assert(protocol("start","Incompatible",1) == "live-candidate")
    protocol("barrier","Incompatible","protocol-refusal")
    protocol("stop","Incompatible","CleanIfRunning")
    protocol("barrier","Host","protocol-host-after")
    protocol("barrier","A","protocol-a-after")
    assert(not pcall(protocol,"start","B",1) and not done(),"Reused incompatible issuance")
end

function verify(ctx,spec,work)
    for _,mode in ipairs({"early","cancel","missing","lost-log"}) do exercise(ctx,spec,work,mode) end
    crash_evidence(ctx,work)
    boundaries(ctx)
    local exits = import("tools.pipeline.domains.launch.role_exit_checks",{rootdir=ctx.root,anonymous=true})
    exits.verify(ctx,work)
end
