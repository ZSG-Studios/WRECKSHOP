-- Receiver-only controls. The deciding producer is supplied by the joined fixture.
local ids = {Host=100,A=101,Incompatible=102}
local pin = string.rep("A",64)
local private_detail = "WS309 private fixture detail"

function check_refusal(ctx,work,arm,confirm)
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local live = import("tools.pipeline.domains.launch.live_roles",opts)
    local status = import("tools.pipeline.domains.launch.status",opts)
    local pcall = import("lib.lua.pcall",{anonymous=true})
    local folder = path.join(work,arm.id)
    assert(not os.exists(folder) and not os.islink(folder),"Expected fresh Protocol fixture directory")
    os.mkdir(folder)
    local current = {root=ctx.root,work_dir=folder,launch_record={},cancelled=function() return false end}
    local deadline = os.mclock()+30000
    local acquired,events = {},{}
    local calls = 0
    local function event(name) events[#events+1]=name end
    local process = {}
    function process.start(_,request)
        local role = path.filename(request.dir)
        local pid = assert(ids[role],"Unexpected successor acquisition")
        assert(not acquired[role] and not os.exists(request.dir) and not os.islink(request.dir))
        local attempt = {capture=string.format("%032x",pid)}
        acquired[role]=attempt
        event("start-" .. role)
        os.mkdir(request.dir)
        data.write(path.join(request.dir,"running.json"),{schema=1,pid=pid,capture=attempt.capture})
        return {attempt=attempt,child_exit=function() end,poll=function() return false end,
            log_status=function()
                local active={IsFaulted=false,IsCanceled=false,IsCompleted=false}
                return {active,active}
            end,
            observe_client=function() raise("Unexpected client observation") end,
            cancel=function() event("cancel-" .. role) end,
            finish=function(disposal)
                assert(disposal)
                event("finish-" .. role)
                return {pid=pid,cleanup_failed=false}
            end}
    end

    local provider={images={server="inert-server",client="inert-client"},incompatible="inert-incompatible"}
    function provider.request(role,attempt)
        assert(ids[role] and attempt==1,"Unexpected successor request")
        return {}
    end
    function provider.started(role,attempt,pid,dir)
        return attempt==1 and pid==ids[role] and dir==path.join(folder,role)
    end
    function provider.confirm_barrier(name,role,attempt,pid,capture,limit)
        assert(attempt==1 and pid==ids[role] and capture==acquired[role].capture and limit==deadline)
        if name=="protocol-refusal" then
            assert(role=="Incompatible")
            calls=calls+1
            return confirm(current,name,role,attempt,pid,capture,limit)
        end
        return {name=name,role=role,attempt=attempt,pid=pid,capture=capture,sha256=pin}
    end
    function provider.execute(ops)
        ops.start("Host",1)
        ops.barrier("Host","host-ready")
        ops.start("A",1)
        ops.barrier("A","a-exit")
        ops.start("Incompatible",1)
        ops.barrier("Incompatible","protocol-refusal")
        raise("Refusal fixture unexpectedly returned")
    end
    function provider.drain_workers() event("drain"); return true end
    function provider.release()
        event("release")
        if arm.dirty then
            current.daybreak_release_result={complete=false,failures={"original observation handle closure unresolved"}}
            raise("%s",private_detail)
        end
        return true
    end

    local ok,why = pcall(live.supervise,current,process,{mode="Protocol",
        pins={ArtifactSha256={client=pin}},incompatible=string.rep("B",64),verify=function() end},
        provider,deadline,false)
    local record=current.launch_record
    local phase="verify-role-barrier"
    local primary=arm.primary or (arm.primaryOnly and arm.primaryOnly.reason) or "Session failed during " .. phase
    local primaryPhase=arm.primaryOnly and arm.primaryOnly.phase or phase
    local terminal=primary .. (arm.dirty and "; Provider session release remains unconfirmed" or "")
    assert(not ok and calls==1 and record.phase==phase and record.failureCode==arm.code)
    assert(record.primaryFailure.phase==primaryPhase and record.primaryFailure.reason==primary)
    if arm.primaryOnly then assert(record.primaryFailure==arm.primaryOnly) end
    assert(current.launch_failure==terminal and tostring(why):find(terminal,1,true))
    assert(record.released==(not arm.dirty) and table.concat(record.cleaned,",")=="Incompatible,A,Host")
    assert(acquired.Host.barriers["host-ready"] and acquired.A.barriers["a-exit"])
    assert(not acquired.B and not acquired.Incompatible.barriers)
    assert(table.concat(events,",")=="start-Host,start-A,start-Incompatible,cancel-Host,cancel-A,cancel-Incompatible," ..
        "finish-Incompatible,finish-A,finish-Host,drain,release")

    record.providerCleanup=status.cleanup_observation(current.daybreak_preparation_result,current.daybreak_release_result)
    record.result="fail"
    local launcher,result=path.join(folder,"launcher.json"),path.join(folder,"result.json")
    local final=status.publish(current.launch_failure,record,function(value)
        data.write(launcher,value)
        return hash.sha256(launcher):upper()
    end,function(value) data.write(result,value); return true end)
    local saved,receipt=data.read(launcher),data.read(result)
    assert(final==terminal and saved.result=="fail" and saved.failureCode==arm.code)
    assert(saved.phase==phase and saved.primaryFailure.phase==primaryPhase and saved.primaryFailure.reason==primary)
    assert(receipt.result=="fail" and receipt.exitCode==1 and receipt.error==terminal)
    assert(receipt.launcherSha256==hash.sha256(launcher):upper() and receipt.failureCode==nil)
    if arm.dirty then
        assert(saved.providerCleanup.release=="unconfirmed" and saved.providerCleanup.unresolved.observer==true)
    else assert(saved.providerCleanup==nil) end
    for _,file in ipairs({launcher,result}) do
        assert(not io.readfile(file,{encoding="binary"}):find(private_detail,1,true))
    end
    return saved
end

function check(ctx,work)
    local cutoff="protocol refusal missed original B cutoff"
    for _,arm in ipairs({
        {id="cutoff",message=cutoff,code="protocol-refusal-missed-original-b-cutoff"},
        {id="wait-expired",message="original protocol refusal wait expired",
            code="original-protocol-refusal-wait-expired",dirty=true},
        {id="bad-binding",message="native protocol refusal does not match original candidate/window/schema",
            code="native-protocol-refusal-does-not-match-original-candidate-window-schema"},
        {id="ambiguous",message="ambiguous original protocol occurrence",code="ambiguous-original-protocol-occurrence"},
        {id="opaque",message=private_detail,code="unclassified",dirty=true},
        {id="prior-fixed",message=cutoff,prior="session-deadline-expired",code="session-deadline-expired",dirty=true},
        {id="prior-unknown",message=cutoff,prior="unclassified",code="unclassified"},
        {id="prior-cause",message=cutoff,primary="Session deadline expired",code="session-deadline-expired",dirty=true},
        {id="prior-primary-only-unknown",message=cutoff,code="unclassified",dirty=true,
            primaryOnly={phase="approved-session-preparation",reason="Earlier fixture failure"}},
        {id="prior-primary-only-fixed",message=cutoff,code="session-deadline-expired",dirty=true,
            primaryOnly={phase="approved-session-preparation",reason="Session deadline expired"}}
    }) do
        local saved=check_refusal(ctx,work,arm,function(current)
            current.launch_record.failureCode=arm.prior
            current.launch_failure=arm.primary
            current.launch_record.primaryFailure=arm.primaryOnly
            raise("%s",arm.message)
        end)
        assert(saved.providerFailure==nil,"Receiver authored an object for an injected failure")
    end
    return true
end
