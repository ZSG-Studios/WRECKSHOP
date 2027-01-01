-- Use the public supervisor with inert handles; the provider owns its internal readiness wait.
local function timing_order(row, ...)
    assert(row and row.attempt == 1,"Missing original role timing")
    local previous
    for _, key in ipairs({...}) do
        local value = row[key]
        assert(type(value) == "number" and (previous == nil or value >= previous),
               "Missing or out-of-order role time: " .. key)
        previous = value
    end
end

local function early_startup(ctx, mode, phase, expected, compact, paired)
    local opts = {rootdir=ctx.root,anonymous=true}
    local roles = import("tools.pipeline.domains.launch.live_roles",opts)
    local data = import("tools.pipeline.core.data",opts)
    local pcall = import("lib.lua.pcall",{anonymous=true})
    local dir = path.join(ctx.work_dir,"session-adapter-observation-refusal",mode .. (compact and "-compact" or ""))
    assert(not os.exists(dir) and not os.islink(dir),"Expected fresh early startup fixture")
    os.mkdir(dir)
    local current = {root=ctx.root,work_dir=dir,launch_record={},cancelled=ctx.cancelled}
    if paired then
        current.command,current.host,current.target = "live-session","windows","windows"
        current.host_arch,current.target_arch = "x86_64","x86_64"
    end
    local input = {mode="EarlyMovement",pins={ArtifactSha256={}},verify=function() end}
    local env, previous_scope, request_buckets
    if compact then
        previous_scope, request_buckets = {}, {}
        input.compactRolePublicationSha256 = string.rep("A",64)
        env = {role_hash_image="inert-supervisor",compact_role_publication_sha256=input.compactRolePublicationSha256,
               live_role_hash_timing=previous_scope}
        current._launch_environment = env
    end
    local capture = {Host=string.rep("1",32),A=string.rep("2",32),B=string.rep("3",32)}
    local pid = {Host=93,A=94,B=95}
    if mode == "paired-duplicate-pid" then pid.B = pid.A end
    local reached_b = paired or mode == "b-started-refusal"
    local deadline = os.mclock()+10000
    local order = {}
    local function event(name) table.insert(order,name) end
    local function provider_failure() raise("fixture provider detail") end
    local handles, stopping = {}, {}
    local process = {start=function(_,request)
        local role = path.filename(request.dir)
        event("start-" .. role)
        assert((role == "Host" or (reached_b and pid[role])) and request.dir == path.join(dir,role) and
               request.deadline == deadline and request.stream_status == true and
               request.argv[1] == "inert-" .. role,"Wrong original role request")
        if paired and role ~= "Host" then
            assert(request.envs.WRECKSHOP_PAIRED_READY == role,"Missing original paired role selector")
        end
        local attempt = {capture=capture[role]}
        local handle = {
            attempt=attempt,
            poll=function() return stopping[role] == true end,
            child_exit=function() end,
            log_status=function(observed_pid)
                assert(observed_pid == pid[role],"Wrong observed role")
                return {
                    {IsFaulted=false,IsCanceled=false,IsCompleted=false},
                    {IsFaulted=false,IsCanceled=false,IsCompleted=false}
                }
            end,
            cancel=function() event("cancel-" .. role) end,
            finish=function(cleanup)
                assert(cleanup == true or (paired and stopping[role]),"Expected original role cleanup")
                event("finish-" .. role)
                if stopping[role] then
                    attempt.closed,attempt.pid = true,pid[role]
                    attempt.terminal_sha256,attempt.exitSha256 = string.rep("D",64),string.rep("E",64)
                    attempt.streams,attempt.startedAt,attempt.exitedAt = {},1,2
                end
                return {pid=pid[role],code=0,cleanup_failed=false}
            end
        }
        os.mkdir(request.dir)
        data.write(path.join(request.dir,"running.json"),{schema=1,pid=pid[role],capture=capture[role]})
        handles[role] = handle
        return handle
    end}
    if compact then
        local launch = import("tools.pipeline.domains.launch.process",opts)
        process.with_live_role_hash_timing = launch.with_live_role_hash_timing
    end
    local provider = {
        images={},
        request=function(role,attempt)
            event("request-" .. role)
            assert(attempt == 1,"Unexpected role attempt")
            if compact then
                local bucket = env.live_role_hash_timing
                assert(bucket and bucket ~= previous_scope and table.empty(bucket),"Wrong compact request timing scope")
                request_buckets[role] = bucket
                local image = role == "Host" and "server" or "client"
                -- Inert timing data exercises the public scope, without hashing any executable.
                bucket[image] = {attempts=1,samples=1,preMs=1,openMs=2,waitMs=3,returnMs=4,postMs=5}
            end
            if role == "A" and not reached_b then provider_failure() end
            assert(role == "Host" or (reached_b and pid[role]),"Unexpected provider request")
            local request = {argv={"inert-" .. role}}
            if paired and role ~= "Host" then
                local selected_role = role
                if mode == "wrong-paired-role" and role == "B" then selected_role = "A" end
                request.envs = {WRECKSHOP_PAIRED_READY=selected_role}
            end
            return request
        end,
        started=function(role,attempt,observed_pid,work)
            event("confirm-" .. role)
            assert(handles[role] and attempt == 1 and observed_pid == pid[role] and work == path.join(dir,role),
                   "Wrong original role acquisition")
            if mode == "confirm-refusal" or (role == "B" and not paired) then provider_failure() end
            return true
        end,
        execute=function(ops)
            assert(ops.paired_ready == nil and ops.connect_ready == nil,"Ordinary provider gained paired operations")
            ops.start("Host",1)
            if mode == "wait-refusal" then
                event("provider-wait")
                provider_failure()
            end
            ops.start("A",mode == "client-attempt-refusal" and 2 or 1)
            if reached_b then ops.start("B",1) end
        end,
        drain_workers=function() event("drain-workers"); return true end,
        release=function() event("release"); return true end
    }
    local closed
    if paired then
        provider.paired_readiness = true
        function provider.paired_ready()
            event("paired-ready")
            return mode ~= "paired-ready-refused"
        end
        function provider.connect_ready(role)
            event("connect-" .. role)
            if mode == "paired-release-refused" then return "unconfirmed" end
            return true
        end
        function provider.request_stop(role, stop_mode, stop_deadline)
            assert(stop_mode == "Clean" and stop_deadline == deadline,"Changed paired stop request")
            event("stop-" .. role)
            stopping[role] = true
            return true
        end
        function provider.diagnostics(role)
            if role == "Host" then return {"host_stop phase=requested","host_stop phase=complete"},{} end
            return {"client_leave phase=requested scope=local epoch=1 tick=1",
                    "client_leave phase=disconnected scope=local epoch=1"},{},1
        end
        function provider.stopped(role, observed_pid)
            assert(stopping[role] and observed_pid == pid[role],"Changed paired stop identity")
            return true
        end
        function provider.complete() return true end
        closed = {fixture=true}
        function provider.closed_collection() return closed end
        function provider.execute(ops)
            ops.start("Host",1)
            ops.start("A",1)
            ops.start("B",1)
            if mode == "paired-connect-before-ready" then ops.connect_ready("A") end
            assert(ops.paired_ready() == true)
            assert(ops.connect_ready("A") == true and ops.connect_ready("B") == true)
            for _, role in ipairs({"B","A","Host"}) do ops.stop(role,"Clean") end
            return true
        end
    end
    local ok, result, collection = pcall(roles.supervise,current,process,input,provider,deadline,true)
    local record = current.launch_record
    local timing = assert(record.earlyStartup,"Missing collecting EarlyMovement observation")
    if paired then
        local readiness = assert(timing.pairedReadiness,"Paired launcher operations were not installed")
        assert(timing.clock == "xmake-os.mclock-ms" and timing.deadlineMs == deadline and
               table.concat(order,",") == expected and record.released == true,
               "Paired readiness changed the dispatch or cleanup order: " .. mode)
        if phase then
            assert(not ok and record.primaryFailure and record.primaryFailure.phase == phase and collection == nil and
                   readiness.release.A.verifiedMs == nil and readiness.release.B.enteredMs == nil,
                   "Refused paired startup advanced beyond its original boundary: " .. mode)
            if mode == "paired-release-refused" then
                assert(readiness.ready.verifiedMs and readiness.release.A.returnedMs,
                       "Rejected A release lost the observed ready or release boundary")
            else
                assert(readiness.release.A.enteredMs == nil,"Refused readiness reached the A release")
            end
            if mode == "paired-ready-refused" then
                assert(readiness.ready.returnedMs and readiness.ready.verifiedMs == nil,
                       "False paired readiness gained verification credit")
            end
        else
            assert(ok and result == true and collection == closed,
                   "Original paired fixture did not reach closure")
            local previous = timing.roleStarts.B.runningObservedMs
            for _, boundary in ipairs({readiness.ready,readiness.release.A,readiness.release.B}) do
                assert(previous <= boundary.enteredMs and boundary.enteredMs <= boundary.returnedMs and
                       boundary.returnedMs <= boundary.verifiedMs,"Unordered readiness or release interval")
                previous = boundary.verifiedMs
            end
        end
        if compact then
            assert(env.live_role_hash_timing == previous_scope and table.empty(previous_scope),
                   "Paired compact timing scope was not restored")
            for _, role in ipairs({"Host","A","B"}) do
                local hash_timing = timing.roleStarts[role].nativeRoleHashTiming
                assert(hash_timing and hash_timing.request == request_buckets[role] and request_buckets[role],
                       "Paired compact request lost its original timing bucket")
            end
        end
        return
    end
    local err = result
    local reason = "Session failed during " .. phase
    assert(not ok and tostring(err):find(reason,1,true) and not tostring(err):find("fixture provider detail",1,true) and
           record.primaryFailure.phase == phase and record.primaryFailure.reason == reason and record.phase == phase,
           "Wrong public early startup refusal")
    local spans = timing.roleStarts
    local host = spans.Host
    if type(timing.hostRunningObservedMs) ~= "number" then
        local missing_stage = "before Host request"
        if host and host.processStartReturnedMs then
            missing_stage = "Host running observation"
        elseif host and host.requestReturnedMs then
            missing_stage = "Host process start"
        elseif host and host.requestEnteredMs then
            missing_stage = "Host request"
        end
        raise("Missing actual Host acquisition time during %s",missing_stage)
    end
    assert(timing.clock == "xmake-os.mclock-ms" and timing.deadlineMs == deadline,"Wrong early startup clock or deadline")
    assert(timing.pairedReadiness == nil,"Ordinary startup gained paired readiness timing")
    timing_order(host,"controllerEnteredMs","requestEnteredMs","requestReturnedMs",
                 "processStartEnteredMs","processStartReturnedMs","runningObservedMs")
    assert(host.runningObservedMs == timing.hostRunningObservedMs and
           host.startedReturnedMs == timing.hostStartConfirmedMs and
           host.controllerReturnedMs == timing.hostStartReturnedMs,"Legacy Host times differ from the role span")
    if mode == "confirm-refusal" then
        assert(timing.hostStartConfirmedMs == nil and timing.hostStartReturnedMs == nil,
               "Failed Host confirmation acquired completion times")
    else
        timing_order(host,"runningObservedMs","startedReturnedMs","controllerReturnedMs")
        assert(type(timing.hostStartConfirmedMs) == "number" and type(timing.hostStartReturnedMs) == "number" and
               timing.hostStartConfirmedMs >= timing.hostRunningObservedMs and
               timing.hostStartReturnedMs >= timing.hostStartConfirmedMs,"Wrong Host confirmation order")
    end
    if mode == "client-request-refusal" or mode == "client-attempt-refusal" or reached_b then
        assert(type(timing.firstClientRequestedMs) == "number" and
               timing.firstClientRequestedMs >= timing.hostStartReturnedMs and timing.failureObservedMs == nil,
               "Client request failure was reported as a pre-client wait")
    else
        assert(timing.firstClientRequestedMs == nil and type(timing.failureObservedMs) == "number" and
               timing.failureObservedMs >= (timing.hostStartReturnedMs or timing.hostRunningObservedMs),
               "Pre-client failure lost its time or gained a client request")
    end
    if reached_b then
        timing_order(spans.A,"controllerEnteredMs","requestEnteredMs","requestReturnedMs","processStartEnteredMs",
                     "processStartReturnedMs","runningObservedMs","startedReturnedMs","controllerReturnedMs")
        timing_order(spans.B,"controllerEnteredMs","requestEnteredMs","requestReturnedMs","processStartEnteredMs",
                     "processStartReturnedMs","runningObservedMs")
        assert(timing.firstClientRequestedMs <= spans.A.controllerEnteredMs and
               spans.A.controllerReturnedMs <= spans.B.controllerEnteredMs and
               spans.B.startedReturnedMs == nil and spans.B.controllerReturnedMs == nil,
               "Failed B observation gained a return or reordered a previous start")
        assert(table.concat(record.cleaned,",") == "B,A,Host","Original multi-role cleanup changed")
    else
        assert(not os.exists(path.join(dir,"A")) and not os.islink(path.join(dir,"A")) and
               spans.B == nil and table.concat(record.cleaned,",") == "Host",
               "Fixture gained a client process or lost original Host closure")
        if mode == "client-request-refusal" then
            timing_order(spans.A,"controllerEnteredMs","requestEnteredMs")
            assert(timing.firstClientRequestedMs <= spans.A.controllerEnteredMs and spans.A.requestReturnedMs == nil and
                   spans.A.processStartEnteredMs == nil,"Failed A request gained a return or process start")
        else
            assert(spans.A == nil,"Unaccepted A dispatch gained a role span")
        end
    end
    for role,handle in pairs(handles) do
        assert(handle.attempt.role == role and handle.attempt.attempt == 1 and handle.attempt.runningSha256,
               "Wrong original running identity")
        assert(spans[role].verifyEnteredMs == nil and spans[role].packageCheckEnteredMs == nil and
               spans[role].confirmEnteredMs == nil,"Inert process stub gained nested verification credit")
    end
    assert(timing.firstClientPackageCheckEnteredMs == nil and timing.firstClientPackageCheckReturnedMs == nil,
           "Legacy A package timing gained verification credit")
    for role,span in pairs(spans) do
        if compact then
            local hash_timing = assert(span.nativeRoleHashTiming,"Missing compact role timing")
            assert(hash_timing.request == request_buckets[role] and hash_timing.verify == nil and
                   hash_timing.confirm == nil,"Compact phase timing escaped its request boundary")
            local image = role == "Host" and "server" or "client"
            local sample = hash_timing.request[image]
            assert(sample.attempts == 1 and sample.samples == 1 and sample.waitMs == 3,
                   "Original compact request timing was lost")
        else
            assert(span.nativeRoleHashTiming == nil,"Ordinary role gained compact timing")
        end
    end
    if compact then
        assert(env.live_role_hash_timing == previous_scope and table.empty(previous_scope),
               "Compact timing scope was not restored after teardown")
    end
    assert(record.released == true,"Original fixture release was lost")
    assert(table.concat(order,",") == expected,"Changed original acquisition or cleanup order")
end

local function post_stop_job_observation(ctx)
    local process = import("tools.pipeline.domains.launch.process",{rootdir=ctx.root,anonymous=true})
    local pid, capture = 93, "11112222333344445555666677778888"
    local function terminal(cancelled)
        return {pid=pid,code=cancelled and 1 or 0,cancelled=cancelled,timed_out=false,
            cleanup_failed=false,accounting_complete=true,held=cancelled,
            remaining=cancelled and {"original-child"} or {},
            capture_status={schema=1,pid=pid,capture=capture,final=true}}
    end
    for _, cancelled in ipairs({false,true}) do
        local row = terminal(cancelled)
        assert(not process.post_stop_job_empty(row,pid,capture),
               "Historical terminal without Job observation gained post-stop credit")
        row.post_stop_job_empty = false
        assert(not process.post_stop_job_empty(row,pid,capture),"An explicit negative Job observation passed")
        row.post_stop_job_empty = 1
        assert(not process.post_stop_job_empty(row,pid,capture),"Numeric Job observation passed")
        row.post_stop_job_empty = true
        assert(process.post_stop_job_empty(row,pid,capture),"Bound post-stop Job observation lost")
        assert(not process.post_stop_job_empty(row,pid+1,capture) and
               not process.post_stop_job_empty(row,pid,"other-capture"),"Post-stop proof accepted another owner")
        row.capture_status.final = false
        assert(not process.post_stop_job_empty(row,pid,capture),"Live snapshot gained post-stop credit")
        row.capture_status.final, row.capture_status.pid = true,pid+1
        assert(not process.post_stop_job_empty(row,pid,capture),"Mismatched terminal capture PID accepted")
        assert(row.cancelled == cancelled and row.code == (cancelled and 1 or 0) and
               row.held == cancelled and #row.remaining == (cancelled and 1 or 0),
               "Post-stop observation changed the original session outcome or pre-stop facts")
    end
end

-- Inert dispatch control: a false ordinary observation must stop before the next boundary.
function run(ctx)
    local opts={rootdir=ctx.root,anonymous=true}
    local adapter=import("tools.pipeline.domains.daybreak.session_order",opts)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local input={mode="Protocol"}
    local plan={Steps={
        {Action="Start",Role="Host",Attempt=1},
        {Action="Wait",Role="Host",Signal="host-ready"},
        {Action="Start",Role="A",Attempt=1},
        {Action="Wait",Role="A",Signal="a-baseline",ByTick=10},
        {Action="Wait",Role="A",Signal="a-exit",Tick=20},
        {Action="ProbeProtocol",Role="Incompatible",Attempt=1},
        {Action="Start",Role="B",Attempt=2},
        {Action="Wait",Role="B",Signal="b-first-join",ByTick=30},
        {Action="Stop",Role="B",Mode="Clean"},
        {Action="Stop",Role="A",Mode="Clean"},
        {Action="Stop",Role="Host",Mode="Clean"},
    }}
    local rows=adapter.project(input,plan)
    assert(rows[4].kind=="observe" and rows[4].value=="a-baseline",
        "Original ordinary observation target changed")
    local calls,before_calls,wait_calls=0,0,0
    local ops,complete=adapter.bind(ctx,input,function(kind,role,value)
        calls=calls+1
        if calls==1 then assert(kind=="start" and role=="Host" and value==1)
        elseif calls==2 then assert(kind=="barrier" and role=="Host" and value=="host-ready")
        else assert(calls==3 and kind=="start" and role=="A" and value==1) end
    end)
    local dispatched=false
    local ok,err=pcall(function()
        dispatched=adapter.execute(rows,ops,function()
            before_calls=before_calls+1
            return true
        end,function(row)
            wait_calls=wait_calls+1
            assert(row==rows[4] and row.source.Signal=="a-baseline" and row.source.ByTick==10,
                "Ordinary observation lost its original bound")
            return false
        end)
    end)
    assert(not ok and tostring(err):find("Original scenario observation unavailable",1,true),
        "False observation did not produce the original refusal")
    assert(calls==3 and before_calls==4 and wait_calls==1,
        "Dispatch continued or repeated observation after refusal")
    assert(dispatched==false and not complete(),"Refused observation gained dispatch/order completion")
    local host = "request-Host,start-Host,confirm-Host"
    local cleanup = ",cancel-Host,finish-Host,drain-workers,release"
    early_startup(ctx,"wait-refusal","await-provider-first-client",host .. ",provider-wait" .. cleanup)
    early_startup(ctx,"confirm-refusal","confirm-original-host-start",host .. cleanup)
    early_startup(ctx,"client-request-refusal","verify-role-image",host .. ",request-A" .. cleanup)
    early_startup(ctx,"client-attempt-refusal","first-client-request",host .. cleanup)
    local through_b = host .. ",request-A,start-A,confirm-A,request-B,start-B,confirm-B" ..
                      ",cancel-Host,cancel-A,cancel-B,finish-B,finish-A,finish-Host,drain-workers,release"
    early_startup(ctx,"b-started-refusal","verify-role-image",through_b)
    early_startup(ctx,"b-started-refusal","verify-role-image",through_b,true)
    early_startup(ctx,"client-request-refusal","verify-role-image",host .. ",request-A" .. cleanup,true)
    if os.host() == "windows" then
        local through_a = host .. ",request-A,start-A,confirm-A"
        local originals = through_a .. ",request-B,start-B,confirm-B"
        local clean = ",paired-ready,connect-A,connect-B,stop-B,finish-B,stop-A,finish-A,stop-Host,finish-Host" ..
                      ",drain-workers,release"
        local cancel_a = ",cancel-Host,cancel-A,finish-A,finish-Host,drain-workers,release"
        local cancel_b = ",cancel-Host,cancel-A,cancel-B,finish-B,finish-A,finish-Host,drain-workers,release"
        early_startup(ctx,"paired-closure",nil,originals .. clean,false,true)
        early_startup(ctx,"paired-closure",nil,originals .. clean,true,true)
        early_startup(ctx,"paired-connect-before-ready","verify-role-image",originals .. cancel_b,false,true)
        early_startup(ctx,"wrong-paired-role","verify-role-image",through_a .. ",request-B" .. cancel_a,false,true)
        early_startup(ctx,"paired-duplicate-pid","paired-ready",originals .. cancel_b,false,true)
        early_startup(ctx,"paired-ready-refused","paired-ready",originals .. ",paired-ready" .. cancel_b,false,true)
        early_startup(ctx,"paired-release-refused","connect-ready-A",originals .. ",paired-ready,connect-A" .. cancel_b,
                      false,true)
    end
    post_stop_job_observation(ctx)
    return true
end
