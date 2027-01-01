-- Exercise the real public session controller with inert handles only.
local pcall = import("lib.lua.pcall",{anonymous=true})

-- A control passes only when the code under test refuses for its own stated reason.
local STEP = "Unexpected role operation or attempt"
local function refused(label,reason,fn,...)
    local ok,problem = pcall(fn,...)
    assert(not ok and tostring(problem):find(reason,1,true),
           label .. ": expected " .. reason .. ", got " .. (ok and "acceptance" or tostring(problem)))
end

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
        assert(record.failureCode == "exited-early-with-code","early exit lost its fixed code")
        assert(record.primaryFailure.reason == spec.early and
               current.launch_failure == spec.early .. "; Role cleanup unresolved for Host" and
               #record.cleaned == 0 and table.concat(order,",") == "close-Host,workers,release",
               "early child exit or unresolved cleanup obscured")
    elseif mode == "missing" or mode == "lost-log" then
        assert(record.failureCode == "log-capture-failed","log failure lost its fixed code")
        assert(record.primaryFailure.reason == "Host log capture failed" and
               current.launch_failure == record.primaryFailure.reason and table.concat(record.cleaned,",") == "Host" and
               table.concat(order,",") == "signal-Host,close-Host,workers,release",
               "missing log failure or Host cleanup")
    else
        assert(record.failureCode == "live-session-cancelled","cancellation lost its fixed code")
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
    local exit = "Missing matching original-handle crash exit"
    assert(confirm(1) == proof,"Supervisor crash status differs")
    refused("Supervisor crash status differs",exit,confirm,0)
    for key,value in pairs({pid=8,code=1,cancelled=true,timed_out=true,cleanup_failed=true,
                            accounting_complete=false,held=true,remaining={"child"},simulated_crash=false}) do
        local saved = row[key]
        row[key] = value
        refused("Invalid crash terminal accepted for " .. key,exit,confirm,1)
        row[key] = saved
    end
    for key,value in pairs({pid=8,role="Host",attempt=2,capture=token,request=capture,code=1,event="cancel"}) do
        local saved = proof[key]
        proof[key] = value
        refused("Unbound crash evidence accepted for " .. key,exit,confirm,1)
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
           capture .. ":" .. record.crash_request,"Missing or repeated original request")
    refused("Missing or repeated original request","Unexpected original client observation",issue)
    row.lifetime = {schema=1,capture=capture,pid=7,role="B",attempt=1,created="1",exited="2"}
    refused("Unrelated request supplied crash evidence",exit,binding.terminal,row,1)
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
    refused("Full skipped Blank",STEP,full,"start","A",1)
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
    refused("Full crash skipped the original Host checkpoint",STEP,skipped,"stop","BClean","Crash")
    assert(not completed(),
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
    local function begin_pair()
        local take,done = order.bind({mode="EarlyMovement"},true)
        local function step(kind,role,value)
            return take(kind,role,value,function() return true end)
        end
        step("start","Host",1)
        step("start","A",1)
        return step,done
    end
    local missing_b,missing_b_done = begin_pair()
    refused("Paired readiness skipped original B",STEP,missing_b,"paired-ready")
    assert(not missing_b_done(),"Paired readiness skipped original B")
    local function after_pair()
        local step,done = begin_pair()
        step("start","B",1)
        assert(step("paired-ready"),"Paired readiness success was lost")
        return step,done
    end
    local out_of_order,ordering_done = after_pair()
    refused("B connected before A",STEP,out_of_order,"connect-ready","B")
    assert(not ordering_done(),"B connected before A")
    local duplicate,duplicate_done = after_pair()
    refused("Repeated paired readiness passed",STEP,duplicate,"paired-ready")
    assert(not duplicate_done(),"Repeated paired readiness passed")
    local repeated_a,repeated_a_done = after_pair()
    repeated_a("connect-ready","A")
    refused("Repeated A release passed",STEP,repeated_a,"connect-ready","A")
    assert(not repeated_a_done(),"Repeated A release passed")
    local step,pair_done = after_pair()
    assert(step("connect-ready","A") and step("connect-ready","B"),"Paired release success was lost")
    step("stop","B","Clean")
    step("stop","A","Clean")
    step("stop","Host","Clean")
    assert(pair_done(),"Paired EarlyMovement role order incomplete")
    refused("Paired readiness escaped EarlyMovement","Unexpected paired readiness order",order.bind,{mode="Full"},true)
    local function inside_timeout(variant)
        local act,done = begin("RejoinVariant",variant or "crash-rejoin-inside-timeout")
        assert(act("start","A",1) == nil,"Original A needs ordinary launch")
        return act,done
    end
    local missing_a,missing_a_done = begin("RejoinVariant","crash-rejoin-inside-timeout")
    refused("Crash variant skipped original A",STEP,missing_a,"start","B",1)
    assert(not missing_a_done(),"Crash variant skipped original A")
    local missing_baseline,missing_baseline_done = inside_timeout()
    refused("Original A baseline skipped",STEP,missing_baseline,"start","B",1)
    assert(not missing_baseline_done(),"Original A baseline skipped")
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
    refused("Original A left before replacement",STEP,early,"stop","A","Clean")
    assert(not early_done(),"Original A left before replacement")
    local no_frame,no_frame_done = replacement()
    refused("Replacement skipped presentation",STEP,no_frame,"barrier","Host","replacement-retired-old-peer-before-timeout")
    assert(not no_frame_done(),"Replacement skipped presentation")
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
    refused("Original A exit skipped",STEP,no_exit,"stop","Host","Clean")
    assert(not no_exit_done(),"Original A exit skipped")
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
    refused("Moving-owner accepted scripted original B","Unexpected script on passive rejoin client",
        inputs.script,{ProofId=moving_variant},"B",1,"unexpected")
    refused("Moving-owner accepted unscripted original A","Missing actual rejoin script",inputs.script,moving_inputs,"A",1)

    local overlap,overlap_done = begin("RejoinVariant","concurrent-same-player")
    assert(overlap("start","A",1) == nil)
    overlap("barrier","A","variant-a-first-baseline")
    assert(overlap("start","B",1) == "live-overlap")
    overlap("barrier","B","variant-original-first-baseline")
    overlap("barrier","B","original-holds-after-entry")
    assert(overlap("start","BClean",2) == "live-replacement")
    refused("Replacement skipped presentation",STEP,overlap,"barrier","Host","overlap-retired-old-generation")
    assert(not overlap_done(),
        "Replacement skipped presentation")
    local protocol,done = begin("Protocol")
    protocol("start","A",1)
    protocol("barrier","A","a-exit")
    assert(protocol("start","Incompatible",1) == "live-candidate")
    protocol("barrier","Incompatible","protocol-refusal")
    protocol("stop","Incompatible","CleanIfRunning")
    protocol("barrier","Host","protocol-host-after")
    protocol("barrier","A","protocol-a-after")
    refused("Reused incompatible issuance",STEP,protocol,"start","B",1)
    assert(not done(),"Reused incompatible issuance")
end

local function checked_attempt(ctx,work)
    local opts = {rootdir=ctx.root,anonymous=true}
    local roles = import("tools.pipeline.domains.launch.live_roles",opts)
    local image, worker = path.join(work,"checked-image.txt"),path.join(work,"checked-worker.txt")
    io.writefile(image,"case-owned image bytes")
    io.writefile(worker,"case-owned worker bytes")
    local image_sha = hash.sha256(image):upper()
    local wrong = string.rep("0",64)
    local function refuse(pinned_image,reason)
        local row = {directory="Host",substep="prepare-process"}
        local record = {processes={}}
        local current = {root=ctx.root,work_dir=work,launch_record=record,cancelled=ctx.cancelled}
        local input = {mode="EarlyMovement",pins={ArtifactSha256={server=pinned_image,worker=wrong}},
            verify=function() end}
        local failure
        local process = {start=function(_,request)
            table.insert(record.processes,row)
            local ok, problem = pcall(request.verify,image,nil,row)
            assert(not ok,"Prepared an unapproved role")
            failure = tostring(problem)
            raise("Expected prestart role refusal")
        end}
        local provider = {images={server=image,worker=worker},request=function() return {argv={image}} end,
            execute=function(ops) ops.start("Host",1) end,
            drain_workers=function() return true end,release=function() return true end}
        assert(not pcall(roles.supervise,current,process,input,provider,os.mclock()+60000)
            and failure and failure:find(reason,1,true),"Expected original image or worker refusal")
        assert(record.failureCode == "unclassified","Unlisted failure text selected a code")
        assert(record.processes[1] == row and row.role == nil and row.pid == nil and
            row.checkedScriptSha256 == nil,"Refused attempt acquired a role, PID or script")
        return row.checkedImageSha256
    end
    assert(refuse(wrong,"Changed role image") == nil,"Unchecked image digest retained")
    assert(refuse(image_sha,"Changed worker image") == image_sha,"Successful image check lost from refused attempt")
end

-- The public session entry records a code for a failure outside role supervision.
-- A malformed label is refused before any process, provider or device is touched.
local function session_code(ctx)
    local session = import("tools.pipeline.domains.launch.session",{rootdir=ctx.root,anonymous=true})
    local current = {root=ctx.root,command="live-session",offline=false,launch_record={phase="fixture"}}
    assert(not pcall(session.run,current,{label="Private--Label"}),"Malformed session label accepted")
    assert(current.launch_record.failureCode == "invalid-live-session-label","Session failure lost its fixed code")
end

-- The staged role route keeps the same rule when its supervised process fails.
local function play_code(ctx)
    local play = import("tools.pipeline.domains.launch.play",{rootdir=ctx.root,anonymous=true})
    local current = {command="run",launch_record={phase="fixture"}}
    local process = {run=function() raise("private-value Changed role image") end}
    local row,first = play.run_role(current,process,{})
    assert(not row and first == "run failed during fixture","Role failure text reached the public reason")
    assert(current.launch_record.failureCode == "changed-role-image","Role failure lost its fixed code")
    current.launch_failure = "Session deadline expired"
    row,first = play.run_role(current,process,{})
    assert(first == current.launch_failure and current.launch_record.failureCode == "session-deadline-expired",
           "Supervisor reason did not select the code")
end

-- The published code is chosen from constant messages and copies nothing from the error.
local function fixed_codes(ctx)
    local reason = import("tools.pipeline.domains.launch.reason",{rootdir=ctx.root,anonymous=true})
    assert(reason.code("live_roles.lua:1: Session roles incomplete private-value") == "session-roles-incomplete",
           "Listed failure lost its code or copied private text")
    assert(reason.code("private connection value") == "unclassified","A loose word selected a code")
    assert(reason.code("private-value") == "unclassified" and reason.code(nil) == "unclassified",
           "Unlisted failure text selected a code")
    assert(reason.code("Host exited early with code 17; Native role observation failed") == "exited-early-with-code",
           "A secondary failure hid the first")
    assert(reason.code("Launch timeout, log capture or final drain failed [private-value]") == "launch-timeout",
           "A supervisor failure lost its code")
end

-- Only PendingConnection runs without a Host (WS-184). Every other mode refuses
-- before a process starts.
local function hostless(ctx,work)
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local roles = import("tools.pipeline.domains.launch.live_roles",opts)
    local reason = import("tools.pipeline.domains.launch.reason",opts)
    local function yes() return true end
    local function run(label,mode,removed,execute)
        local current = {root=ctx.root,work_dir=path.join(work,"hostless-" .. label),
            launch_record={phase="fixture"},cancelled=ctx.cancelled}
        os.mkdir(current.work_dir)
        local starts,releases,stopped = 0,0,false
        local process = {start=function(_,request)
            starts = starts+1
            os.mkdir(request.dir)
            data.write(path.join(request.dir,"running.json"),{schema=1,pid=7})
            local pump = {IsFaulted=false,IsCanceled=false,IsCompleted=false}
            return {attempt={},poll=function() return stopped end,child_exit=function() end,
                log_status=function() return {pump,pump} end,cancel=function() end,
                finish=function() return {pid=7,code=0,cleanup_failed=false} end}
        end}
        local provider = {images={},request=function() return {} end,started=yes,stopped=yes,complete=yes,
            confirm_barrier=yes,drain_workers=yes,execute=execute,
            credentials_removed=function() return removed end,
            release=function() releases = releases+1; return true end,
            request_stop=function() stopped = true; return true end,
            diagnostics=function()
                return {"client_leave phase=requested scope=pending_connection epoch=none tick=none",
                        "client_leave phase=disconnected scope=pending_connection epoch=none"},{}
            end}
        local ok = pcall(roles.supervise,current,process,{mode=mode,pins={ArtifactSha256={}},verify=function() end},
            provider,os.mclock()+60000)
        return ok,current.launch_record,starts,releases
    end
    local function quit(ops)
        ops.start("A",1)
        ops.stop("A","Clean")
        return true
    end
    local ok,record,starts,releases = run("quit","PendingConnection",true,quit)
    assert(ok and starts == 1 and releases == 1 and record.released,"Refused the Hostless pending connection run")
    ok,record = run("kept","PendingConnection",false,quit)
    assert(not ok and record.failureCode == "session-roles-incomplete",
           "Accepted a Hostless run without the credential proof")
    ok,record,starts,releases = run("failed","PendingConnection",false,function(ops)
        ops.start("A",1)
        raise("fixture client failure")
    end)
    assert(not ok and releases == 1,"A failed Hostless run skipped credential release")
    for _,row in ipairs({{"full","Full","A"},{"early","EarlyMovement","A"},{"host","PendingConnection","Host"}}) do
        ok,record,starts = run(row[1],row[2],true,function(ops) ops.start(row[3],1); return true end)
        assert(not ok and starts == 0 and record.failureCode == reason.code(STEP),
               "Accepted an unreviewed Host arrangement for " .. row[1])
    end
end

-- A preparation or contact clock failure keeps its first fixed code (WS-235).
local function setup_codes(ctx,work)
    local opts = {rootdir=ctx.root,anonymous=true}
    local reason = import("tools.pipeline.domains.launch.reason",opts)
    local provider = import("tools.pipeline.domains.daybreak.launch",opts)
    local host = reason.code("ordinary Windows primary session required")
    assert(host ~= "unclassified","Preparation message is not listed")
    -- Another host stops the real provider at its first check, before any device.
    local function prepare(failure,code)
        local record = {phase="fixture",failureCode=code}
        local current = {root=ctx.root,host="linux",launch_record=record,launch_failure=failure}
        assert(not pcall(provider.prepare,current,{},{},0),"Preparation accepted another host")
        assert(record.daybreakPreparation.status == "failed","Preparation failure was not recorded")
        return record.failureCode
    end
    assert(prepare() == host,"Preparation failure lost its fixed code")
    assert(prepare("private-value Changed role image") == "changed-role-image",
           "Supervisor reason did not select the preparation code")
    assert(prepare("Session deadline expired","changed-role-image") == "changed-role-image",
           "A later preparation failure replaced the first code")

    -- The observer exits before its first observation, so the session body never starts.
    local folder = path.join(work,"clock-codes")
    os.mkdir(folder)
    local image = path.join(folder,"observer.txt")
    io.writefile(image,"case-owned observer bytes")
    local clock = import("tools.pipeline.domains.launch.contact_clock",opts)
    local function observe(code)
        local closes,entered = 0,false
        local process = {prepare=function() return image end,start=function()
            return {attempt={},poll=function() return true end,child_exit=function() end,
                cancel=function() closes = closes+1 end,finish=function() closes = closes+1 end}
        end}
        local record = {phase="fixture",failureCode=code}
        local current = {root=ctx.root,work_dir=folder,command="live-session",host="windows",target="windows",
            target_arch="x86_64",offline=false,launch_record=record,cancelled=ctx.cancelled}
        assert(not pcall(clock.run,current,process,os.mclock()+60000,function() entered = true end,
                         {mode="ContactDenial",contact={}}),"Contact clock accepted an exited observer")
        assert(not entered and closes == 2,"Contact observer was not closed before the session")
        return record.failureCode
    end
    assert(observe() == reason.code("Contact clock unavailable before preparation"),
           "Contact clock failure lost its fixed code")
    assert(observe("changed-role-image") == "changed-role-image","Contact clock replaced the first code")
end

-- A failure inside the owned preparation block keeps its code when cleanup also fails (WS-235).
-- The real provider imports from ctx.root, so a case-owned root with inert modules reaches that block.
local function owned_block_code(ctx,work)
    local opts = {rootdir=ctx.root,anonymous=true}
    local reason = import("tools.pipeline.domains.launch.reason",opts)
    local provider = import("tools.pipeline.domains.daybreak.launch",opts)
    local root = path.absolute(path.join(work,"owned-preparation"))
    local function put(file,text)
        file = path.join(root,file)
        os.mkdir(path.directory(file))
        io.writefile(file,text)
        return file
    end
    local function module(name,text) put("tools/pipeline/" .. name .. ".lua",text) end
    local pinned = string.rep("A",64)
    module("core/data",[[
local json = import("core.base.json",{anonymous=true})
function read(file) return json.loadfile(file) end
function is_object(value) return type(value) == "table" end
]])
    module("core/build",[[
function private_role() return {receiptSha256=string.rep("A",64)} end
]])
    module("domains/launch/process",[[
function environment(ctx) return ctx.fixture_environment end
function run(ctx,request)
    local argument = request.argv[2]
    return {code=ctx.fixture_accepts == argument and 0 or 1,
        stderr=argument == "--join" and "usage: wreckshop --join" or "usage: wreckshop-worker"}
end
]])
    module("domains/launch/public",[[
function images(e) return e.images end
function stage_target() return "fixture" end
]])
    module("domains/launch/pins",[[
function verify_stage(root,manifest,roles)
    local artifacts,pinned = {},string.rep("A",64)
    for name,file in pairs(roles) do artifacts[name] = hash.sha256(path.join(root,file)):upper() end
    return {ManifestSha256=hash.sha256(manifest):upper(),ProjectIdentity={},ArtifactSha256=artifacts,
        PrivateHelper={sha256=pinned,client=pinned,server=pinned}}
end
function verify_identity() end
]])
    module("domains/launch/stage",[[
function package_identity() return {} end
]])
    module("domains/build/private_files",[[
function holder_unavailable() return nil end
]])
    module("domains/daybreak/observations",[[
function open(ctx) return ctx.fixture_observations end
]])
    module("domains/daybreak/connection",[[
function open(ctx) ctx.fixture_opened = true; return ctx.fixture_connection end
]])
    -- Imported before the owned block and unused by this mode.
    for _,name in ipairs({"daybreak/full","gameplay/plan/full","daybreak/frames","daybreak/outcomes",
            "daybreak/rejoin","daybreak/protocol","daybreak/session_order","daybreak/worker_completion",
            "daybreak/worker_evidence","daybreak/barrier_evidence"}) do
        module("domains/" .. name,"function unused() end\n")
    end
    os.cp(path.join(ctx.root,"tools/pipeline/domains/launch/reason.lua"),
          path.join(root,"tools/pipeline/domains/launch/reason.lua"))

    local images,artifacts,digests = {},{},{}
    for _,role in ipairs({"server","client","worker"}) do
        images[role] = put("images/" .. role .. ".bin","case-owned image bytes")
        digests[role] = hash.sha256(images[role]):upper()
        table.insert(artifacts,{Role=role,Sha256=digests[role],Path="images/" .. role .. ".bin"})
    end
    local manifest = put("run/stage/stage.json","{}")
    local scenario = put("run/scenario.json",'{"Subject":"experiences/movement/multiplayer"}')
    put("tools/pipeline/domains/gameplay/plan/pins.json",
        '{"StockDigest":"' .. hash.sha256(scenario):upper() .. '"}')
    local hook = "tools/pipeline/domains/daybreak/connection.lua"
    local work_dir = path.join(root,"run","work")
    os.mkdir(work_dir)

    local first = "original helper handoff replaced"
    local released,closed = 0,0
    local record = {phase="fixture"}
    local current = {root=root,work_dir=work_dir,host="windows",offline=false,launch_record=record,
        cancelled=function() return false end,
        fixture_environment={suffix=".bin",envs={},images=images},
        fixture_observations={close=function() closed = closed+1; return true end},
        fixture_connection={directory=work_dir,
            prepare=function() raise(first .. " private-value") end,
            release=function() released = released+1; raise("private-cleanup release failure") end}}
    local input = {mode="OfflineLocal",frame_control_requested=false,scenario=scenario,verify=function() end,
        pins={PrivateHelperSha256=pinned,RoleBuildSha256={server=pinned,client=pinned},ArtifactSha256=digests,
              RoleArtifacts=artifacts,HookSha256=hash.sha256(path.join(root,hook)):upper(),
              StageManifestSha256=hash.sha256(manifest):upper(),ProtocolSha256=pinned}}
    local ok,problem = pcall(provider.prepare,current,input,
        {["connection-hooks"]=hook,["pins-file"]="run/pins.json"},os.mclock()+60000)
    assert(not ok,"Owned preparation accepted a failed connection")
    assert(record.clientStartMs and record.workerStartMs,"images were not started before preparation")
    local stage = record.daybreakPreparation
    assert(stage and stage.stage == "connection-setup" and stage.status == "failed" and released == 1 and closed == 1,
           "Preparation did not fail inside the owned block: " .. tostring(problem))
    assert(current.daybreak_preparation_result and current.daybreak_preparation_result.cleanup_complete == false,
           "Failed cleanup was reported complete")
    assert(reason.code(first) ~= "unclassified" and record.failureCode == reason.code(first),
           "A failed cleanup replaced the first preparation code: " .. tostring(record.failureCode))
    local function private(value)
        if type(value) == "string" then return value:find("private-",1,true) ~= nil end
        if type(value) ~= "table" then return false end
        for _,item in pairs(value) do
            if private(item) then return true end
        end
        return false
    end
    assert(not private(record),"Preparation record kept private text")
    -- WS-266: a start that is not the parser's refusal ends the preparation
    -- before any connection is opened.
    for _,case in ipairs({{"--join","client-image-not-ready"},{"--start-check","worker-image-not-ready"}}) do
        local folder = path.join(root,"run","work" .. case[1])
        os.mkdir(folder)
        record = {phase="fixture"}
        current.work_dir,current.launch_record,current.launch_failure = folder,record,nil
        current.fixture_accepts,current.fixture_opened = case[1],nil
        input.verify = function() end
        ok = pcall(provider.prepare,current,input,
            {["connection-hooks"]=hook,["pins-file"]="run/pins.json"},os.mclock()+60000)
        assert(not ok and not current.fixture_opened,"A start that was not refused reached the connection: " .. case[1])
        assert(record.failureCode == case[2],
               "Refused image start lost its code: " .. tostring(record.failureCode))
    end
end

function verify(ctx,spec,work)
    setup_codes(ctx,work)
    owned_block_code(ctx,work)
    hostless(ctx,work)
    fixed_codes(ctx)
    session_code(ctx)
    play_code(ctx)
    checked_attempt(ctx,work)
    for _,mode in ipairs({"early","cancel","missing","lost-log"}) do exercise(ctx,spec,work,mode) end
    crash_evidence(ctx,work)
    boundaries(ctx)
    local exits = import("tools.pipeline.domains.launch.role_exit_checks",{rootdir=ctx.root,anonymous=true})
    exits.verify(ctx,work)
end

-- Fixed adapters only: case data never chooses executable module names.
function check_adapter(ctx,row,spec,work)
    assert(spec.id==row.id,"session adapter fixture identity differs")
    local modules={
        ["session-adapter-crash"]="session-adapter-crash",
        ["session-adapter-moving"]="session-adapter-moving",
        ["session-adapter-concurrent"]="session-adapter-concurrent",
        ["session-adapter-protocol"]="session-adapter-protocol",
        ["session-adapter-prerequisite-refusal"]="session-adapter-prerequisite-refusal",
        ["session-adapter-observation-refusal"]="session-adapter-observation-refusal"
    }
    local name=assert(modules[row.id],"unknown session adapter case")
    local unit=import("tools.tests.suites.launch-terminal.cases."..name,{rootdir=ctx.root,anonymous=true})
    assert(unit.run(ctx,work)==true,"session adapter case incomplete")
    return true
end
