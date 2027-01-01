-- Synthetic unit inputs only; never original process or acceptance evidence.
local pcall=import("lib.lua.pcall",{anonymous=true})
function fixture()
    local start={kind="workerReady",workerPid=20,incarnation=1,sequence=3,originalRef="authority#3"}
    local stop={kind="workerShutdown",workerPid=20,incarnation=1,sequence=4,clean=true,originalRef="authority#4"}
    return {host={pid=10,birthId="100"},starts={["20/1"]=start},stops={["20/1"]=stop},processes={
        {pid=20,birthId="200",parentPid=10,parentBirthId="100",incarnation=1,
        startedRef="worker#1",exitedRef="worker#2",exitCode=0,sourceId="original-process-stream",
        startSequence=1,exitSequence=2}}}
end
local function refused(value,text)
    assert(value.ok==false,"invalid worker evidence accepted")
    for _,message in ipairs(value.errors) do if message:find(text,1,true) then return end end
    assert(false,"expected diagnostic missing: "..text)
end
-- A refusal counts only for its own reason.
local LOST="held role inputs changed or holder lost"
local function says(problem,reason) return problem~=nil and tostring(problem):find(reason,1,true)~=nil end
local function failed_for(reason,ok,problem) return not ok and says(problem,reason) end
local function drained_host()
    return {accounting_complete=true,started=1,remaining={},held=false,cleanup_failed=false,post_stop_job_empty=true}
end

-- A synthetic server package. Hashes and Git are tables and counters, so the
-- real role check runs without a build and each input can change alone.
local function role_package(ctx,work)
    local opt={rootdir=ctx.root,anonymous=true}
    local private=import("tools.pipeline.domains.build.private_files",opt)
    local files=import("tools.pipeline.domains.build.files",opt)
    local json=import("core.base.json",{anonymous=true})
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local project="tools/pipeline/domains/daybreak/native"
    local folder=path.join(work,"live","server")
    local manifests={
        "experiences/movement/experience.toml",
        "addons/luau/movement/server/profile.toml",
    }
    local package={private=private,engine="engine-original",git=0,hashed=0,hashes={},sources={},
        program=path.join(folder,"wreckshop.exe"),worker=path.join(folder,"wreckshop-worker.exe"),
        sibling=path.join(folder,"wreckshop-private-files.exe")}
    os.mkdir(folder);io.writefile(package.sibling,"synthetic helper");io.writefile(package.worker,"synthetic worker")
    package.manifests={}
    for _,name in ipairs(manifests) do
        local file=path.join(work,"embedded",name)
        os.mkdir(path.directory(file))
        io.writefile(file,"# isolated source fixture: "..name.."\n",{encoding="binary"})
        package.manifests[name]=file
    end
    local e={host="windows",target="windows",exe_suffix=".exe",target_triple="x86_64-pc-windows-gnullvm",output=work,temp=work,
        git="git",rustc="rustc",linker="linker",files={}}
    function e.files.file_hash(file) package.hashed=package.hashed+1;return package.hashes[file] or string.rep("A",64) end
    function e.files.entries() return {} end
    function e.files.snapshot(_,names)
        local map={}
        for _,name in ipairs(names) do
            assert(name~="tools/pipeline/domains/launch/native/src/steady_initial_protocol.rs",
                "synthetic server unexpectedly bound the client protocol")
            local isolated=package.manifests[name]
            map[name]=isolated and files.file_hash(isolated) or package.sources[name] or "original"
        end
        for _,name in ipairs({"/Cargo.toml","/Cargo.lock","/src/main.rs"}) do map[project..name]="original" end
        return map
    end
    function e.files.fingerprint(map) return files.fingerprint(map) end
    function e.invoke(_,_,args,options)
        package.git=package.git+1
        local staged=false
        for _,arg in ipairs(args) do staged=staged or arg=="-s" end
        io.writefile(options.stdout,staged and package.engine or "",{encoding="binary"})
    end
    local job={root=ctx.root,cancelled=function() return false end}
    local row={role="server",trial=false,target=e.target_triple,features="server",
        program=e.files.file_hash(package.program),worker=e.files.file_hash(package.worker),
        inputsSha256=private.role_inputs(job,e),privateHelper=private.identity(job,e,package.sibling)}
    json.savefile(package.program..".build.json",row)
    package.job,package.env,package.row=job,e,row
    function package.verified() return (pcall(private.role,job,e,package.program)) end
    -- The refusal text of one verification, or nil when it succeeds.
    function package.refusal()
        local ok,problem=pcall(private.role,job,e,package.program)
        if not ok then return tostring(problem) end
    end
    assert(package.verified(),"synthetic original package refused")
    return package
end

local function fake_holder()
    local holder={alive=true,same=true,held={},closed=0}
    function holder.hold(kind,file) assert(holder.refuse~=kind,"fake holder refused "..kind);holder.held[file]=kind end
    function holder.check() return holder.alive and holder.same end
    function holder.close() holder.closed=holder.closed+1 end
    return holder
end

local function role_start(ctx,work)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local p=role_package(ctx,work)
    local private,e,holder=p.private,p.env,fake_holder()
    p.git=0
    private.begin_role_start(p.job,e,function() return holder end)
    assert(p.verified(),"unchanged role refused under a holder")
    local hashed=p.hashed
    for _=1,3 do assert(p.verified(),"unchanged role refused during one start") end
    assert(p.git==3 and p.hashed==hashed,"a held start repeated a complete verification")
    for file,kind in pairs({[p.program]="file",[p.worker]="file",[p.sibling]="file",[p.program..".build.json"]="file",
            [path.join(ctx.root,"engine")]="tree",[path.join(ctx.root,"game")]="tree",
            [path.join(ctx.root,".git","index")]="file"}) do
        assert(holder.held[file]==kind,"role input not held: "..file)
    end
    assert(private.held_program(e,p.program)==p.row.program,"held program digest differs")
    for _,state in ipairs({"same","alive"}) do
        holder[state]=false
        assert(says(p.refusal(),LOST) and failed_for(LOST,pcall(private.held_program,e,p.program)),
            "reused after a lost or changed hold: "..state)
        holder[state]=true
        assert(says(p.refusal(),LOST),"a later answer restored a lost hold: "..state)
        private.end_role_start(e)
        holder=fake_holder();private.begin_role_start(p.job,e,function() return holder end)
        assert(p.verified(),"fresh hold refused after a lost one")
    end
    holder.alive=false
    assert(failed_for(LOST,pcall(private.confirm_role_start,e)),"start confirmed with a lost holder")
    private.end_role_start(e)
    -- A second request under one hold repeats the engine and source comparison,
    -- which a silent holder cannot satisfy.
    local listed={}
    local game=path.join(ctx.root,"game")
    function e.files.entries(folder) return listed[folder] or {} end
    for _,change in ipairs({"none","engine","source"}) do
        holder=fake_holder()
        private.begin_role_start(p.job,e,function() return holder end)
        assert(p.verified(),"unchanged role refused under a holder")
        private.begin_role_start(p.job,e)
        if change=="engine" then p.engine="engine-changed" end
        if change=="source" then listed[game]={"added.rs"} end
        p.git=0
        local problem=p.refusal()
        local expected=problem==nil
        if change~="none" then expected=says(problem,"held role sources or engine differ") end
        assert(expected and p.git==3,"replacement comparison differs: "..change)
        p.engine,listed[game]="engine-original",nil
        if change=="none" then assert(p.verified() and p.git==3,"comparison repeated inside one request") end
        private.end_role_start(e)
    end
    holder=fake_holder()
    private.begin_role_start(p.job,e,function() return holder end)
    assert(p.verified(),"unchanged role refused under a holder")
    private.end_role_start(e);private.end_role_start(e)
    assert(holder.closed==1,"holder not closed exactly once")
    p.engine="engine-changed"
    assert(says(p.refusal(),"role or worker sources changed since packaging"),"engine change accepted after the role start")
end

-- No prepared supervisor means no holder. Nothing may then be retained.
local function role_holder_missing(ctx,work)
    local p=role_package(ctx,work)
    p.job.launch_record={}
    p.private.begin_role_start(p.job,p.env)
    assert(p.env.role_start==nil,"a start without a holder retained state")
    local reason=p.private.holder_unavailable(p.env)
    assert(reason and p.job.launch_record.roleInputHold.reason==reason,"missing holder reason not recorded")
    local hold=import("tools.pipeline.domains.daybreak.launch",{rootdir=ctx.root,anonymous=true}).replacement_hold
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local function refused_for(expected,...)
        local ok,problem=pcall(...)
        assert(not ok and tostring(problem):find(expected,1,true),"expected refusal missing: "..expected)
    end
    refused_for("RejoinVariant needs a role input holder",hold,"RejoinVariant",nil,reason)
    refused_for("EarlyMovement needs a role input holder",hold,"EarlyMovement",nil,reason)
    hold("EarlyMovement",nil);hold("EarlyMovement","A",nil,false)
    refused_for("replacement has no role input hold from B",hold,"RejoinVariant","BClean",nil,false)
    hold("RejoinVariant","BClean",nil,true);hold("RejoinVariant","B",nil,false);hold("Full",nil,reason)
    p.git=0
    assert(p.verified() and p.verified() and p.git==6,"check without a holder was not complete")
    local stale="role or worker sources changed since packaging"
    for _,change in ipairs({{p.hashes,p.program,"wrong role image or target"},
            {p.hashes,p.worker,"server worker and role receipt disagree"},
            {p.hashes,p.sibling,"private-files receipt mismatch for sha256"},
            {p.sources,"game",stale}}) do
        local map,key,expected=change[1],change[2],change[3]
        map[key]=string.rep("B",64)
        local problem=p.refusal()
        assert(problem and problem:find(expected,1,true),"changed input not refused for its reason: "..key)
        map[key]=nil
        assert(p.verified(),"restored input still refused: "..key)
    end
    for name,file in pairs(p.manifests) do
        local original=assert(io.readfile(file,{encoding="binary"}),"isolated manifest unavailable")
        local sha=hash.sha256(file):upper()
        io.writefile(file,original.."# changed\n",{encoding="binary"})
        local refused=p.refusal()
        io.writefile(file,original,{encoding="binary"})
        assert(hash.sha256(file):upper()==sha,"isolated manifest restore differs: "..name)
        assert(says(refused,stale),"changed manifest bytes not refused for their reason: "..name)
        assert(p.verified(),"restored manifest still refused: "..name)
    end
    p.engine="engine-changed"
    local problem=p.refusal()
    assert(problem and problem:find(stale,1,true),"engine change not refused for its reason")
    p.engine="engine-original"
    assert(p.verified(),"restored engine still refused")
    p.private.end_role_start(p.env)
end

-- A holder that refuses an input, or never answers, leaves nothing reusable.
local function role_holder_refusal(ctx,work)
    local p=role_package(ctx,work)
    local private,e=p.private,p.env
    for _,fault in ipairs({{"refuse","file"},{"refuse","tree"},{"alive",false},{"same",false}}) do
        local holder=fake_holder();holder[fault[1]]=fault[2]
        private.begin_role_start(p.job,e,function() return holder end)
        local reason=fault[1]=="refuse" and "fake holder refused "..fault[2] or LOST
        assert(says(p.refusal(),reason) and says(p.refusal(),reason),"faulty holder accepted: "..fault[1])
        assert(private.held_program(e,p.program)==nil,"refused start retained a verification")
        private.end_role_start(e)
        assert(holder.closed==1 and p.verified(),"release after a faulty holder incomplete: "..fault[1])
    end
end

-- The live provider accepts one marked pre-baseline quit and no other.
local function pending_quit(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local quit=import("tools.pipeline.domains.daybreak.launch",opt).pending_quit
    local status=import("tools.pipeline.domains.launch.status",opt)
    local function step() return {Action="Stop",Mode="Clean",Role="A",PendingConnection=true} end
    local marked=step()
    assert(quit({Steps={marked}},marked,"A"),"planned pre-baseline quit refused")
    local problem,evidence=status.stop_failure("A","Clean",0,{
        "client_leave phase=requested scope=pending_connection epoch=none tick=none",
        "client_leave phase=disconnected scope=pending_connection epoch=none"},{})
    assert(not problem and evidence.verdict=="client-pending-disconnect","planned quit evidence refused")
    assert(not quit({Steps={marked}},marked,"B"),"another role took the planned quit")
    assert(not quit({Steps={marked,step()}},marked,"A"),"two planned quits accepted")
    assert(not quit({Steps={marked}},nil,"A") and not quit(nil,marked,"A"),"quit accepted without its reviewed step")
    for _,change in ipairs({{"Mode","Crash"},{"Mode",nil},{"Action","Start"},{"PendingConnection",nil},
            {"PendingConnection","true"},{"Role","Blank"},{"Role","Host"},{"Role","BClean"}}) do
        local row=step();row[change[1]]=change[2]
        assert(not quit({Steps={row}},row,change[1]=="Role" and change[2] or "A"),"unplanned quit accepted: "..change[1])
    end
end

-- The 10 s limit bounds the client's exit, not the launcher's work after it (WS-184).
local function pending_exit(ctx)
    local check=import("tools.pipeline.domains.daybreak.launch",{rootdir=ctx.root,anonymous=true}).pending_exit_check
    local function times(exited,returned)
        return {provisionedMs=1000,releasedMs=2000,exitedMs=exited,stopReturnedMs=returned}
    end
    check(times(11999,30000))
    for _,row in ipairs({{"late exit",times(12000,12001)},{"missing exit time",times(nil,3000)},
            {"late token",times(3000,61000)}}) do
        local ok,problem=pcall(check,row[2])
        assert(not ok and tostring(problem):find("pending connection quit missed the connection or token limit",1,true),
            "pending quit limit accepted: "..row[1])
    end
end

-- Every mode binds the reviewed hook pin to the provider that runs (WS-226).
local function hook_binding(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local bound=import("tools.pipeline.domains.daybreak.launch",opt).bound_hook
    local provider=path.join(ctx.root,"tools/pipeline/domains/daybreak/connection.lua")
    local digest=hash.sha256(provider):upper()
    local job={root=ctx.root,launch_record={}}
    bound(job,provider,digest)
    assert(job.launch_record.providerHook.sha256==digest,"accepted hook not recorded")
    local other=path.join(ctx.root,"tools/pipeline/domains/daybreak/launch.lua")
    for _,row in ipairs({{provider,string.rep("0",64)},{provider,digest:lower()},{provider,nil},
            {other,digest},{other,hash.sha256(other):upper()}}) do
        assert(failed_for("reviewed hook must bind the actual installed portable connection provider",
            pcall(bound,{root=ctx.root},row[1],row[2])),"unreviewed hook accepted")
    end
end

-- The release report names the step a release reached, and says "returned" only
-- for a complete one (WS-158). No process is started and no build is read.
local function release_report(ctx,work)
    local opt={rootdir=ctx.root,anonymous=true}
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local connection=import("tools.pipeline.domains.daybreak.connection",opt)
    local e={envs={},host="windows",exe_suffix=".exe",target_triple="x86_64-pc-windows-gnullvm",
        files=import("tools.pipeline.domains.build.files",opt),rustc="rustc",linker="linker"}
    local count=0
    local function session()
        count=count+1
        local job={root=ctx.root,host="windows",work_dir=path.join(work,tostring(count)),launch_record={},
            cancelled=function() return false end}
        os.mkdir(job.work_dir)
        local object=connection.open(job,e,path.join(work,"wreckshop.exe"),string.rep("A",64),os.mclock()+60000,
            {image=string.rep("B",64),receipt=string.rep("C",64)})
        return job,object
    end
    local function reported(job,stage,status)
        local report=job.launch_record.daybreakConnectionRelease
        assert(report,"release left no report")
        -- Exactly these fields. A refusal at input-contract has no allowance yet.
        local expected={schemaVersion=true,stage=true,status=true,completeBindings=true,heldBindings=true,
            stages=true,allowanceEndMs=stage~="input-contract" or nil}
        for name in pairs(report) do assert(expected[name],"unexpected release report field: "..name) end
        for name in pairs(expected) do assert(report[name]~=nil,"missing release report field: "..name) end
        -- These sessions retain no private identity, so none is ever compared.
        assert(report.schemaVersion==1 and report.stage==stage and report.status==status and
            report.completeBindings==0 and report.heldBindings==0,
            "wrong release report: "..tostring(report.stage).."/"..tostring(report.status))
    end
    local function refused_at(job,object,stage,purpose)
        assert(not pcall(object.release,purpose),"release accepted at "..stage)
        reported(job,stage,"entered")
    end

    local job,object=session()
    assert(object.release()==true,"empty release refused")
    reported(job,"release-return","returned")

    job,object=session()
    refused_at(job,object,"input-contract","unknown-purpose")

    job,object=session()
    object.unresolved[1]={}
    refused_at(job,object,"private-child-custody")

    job,object=session()
    object.expect("A")
    refused_at(job,object,"original-acquisitions")

    job,object=session()
    local directory=path.join(job.work_dir,"connection")
    local unknown=path.join(directory,"unknown")
    os.mkdir(directory);io.writefile(unknown,"unknown")
    refused_at(job,object,"original-private-content")
    assert(os.isfile(unknown),"refused release removed unknown content")
    -- A refused release stays retryable and then reports completion.
    os.rm(unknown);os.rmdir(directory)
    assert(object.release()==true,"retried release refused")
    reported(job,"release-return","returned")
end

-- A registered role's launcher row names the hold that covered its
-- acquisition, or nothing. The holder is fake and no process is started.
local function role_hold_record(ctx,work)
    local opt={rootdir=ctx.root,anonymous=true}
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local connection=import("tools.pipeline.domains.daybreak.connection",opt)
    local private=import("tools.pipeline.domains.build.private_files",opt)
    local e={envs={},host="windows",exe_suffix=".exe",target_triple="x86_64-pc-windows-gnullvm",
        files=import("tools.pipeline.domains.build.files",opt),rustc="rustc",linker="linker"}
    local job={root=ctx.root,host="windows",work_dir=work,launch_record={},cancelled=function() return false end}
    local program=path.join(work,"wreckshop.exe")
    local object=connection.open(job,e,program,string.rep("A",64),os.mclock()+60000,
        {image=string.rep("B",64),receipt=string.rep("C",64)})
    local holder=fake_holder()
    local function register(role,pid,image)
        local directory=path.join(work,role)
        os.mkdir(directory)
        io.writefile(path.join(directory,"running.json"),
            '{"schema":1,"pid":' .. pid .. ',"capture":"' .. string.rep("a",32) .. '"}')
        object.expect(role)
        local attempt={capture=string.rep("a",32)}
        job.launch_record.processes={attempt}
        return object.register({role=role,pid=pid,directory=directory,image=image}),attempt
    end
    local function hold()
        private.begin_role_start(job,e,function() return holder end)
        e.role_start.roles[program]={program=string.rep("d",64),sinceMs=os.mclock()}
    end

    hold()
    local since=e.role_start.roles[program].sinceMs
    local registered,row=register("A",11,program)
    local recorded=assert(row.imageHold,"no image hold on the launcher row")
    assert(registered and recorded.status=="held" and recorded.pid==11 and
        recorded.sha256==string.rep("D",64) and recorded.sinceMs==since and recorded.acquiredMs>=since,
        "wrong image hold")
    assert(not e.role_start and holder.closed==1,"hold outlived its acquisition")

    registered,row=register("B",12,program)
    assert(registered and not row.imageHold,"an unheld role was recorded as held")

    holder=fake_holder();hold()
    holder.same=false
    assert(failed_for(LOST,pcall(register,"Host",13,program)),"a changed input was accepted")
    assert(not job.launch_record.processes[1].imageHold,"a lost hold was recorded")
end

-- Both contact stops wait for each client's written image, within 5 s and the
-- session deadline. The clock is fake and no process is started.
local function contact_image_wait(ctx,work)
    local opt={rootdir=ctx.root,anonymous=true}
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local startup=import("tools.pipeline.domains.daybreak.contact_startup",opt)
    local observations=import("tools.pipeline.domains.daybreak.observations",opt)
    local core=import("tools.pipeline.core.data",opt)
    local written="client_frame_readback kind=contact screen=Movement path=contact.png\n"
    local count=0
    local function wait(a,b,deadline,exit_at)
        count=count+1
        local records={}
        for role,text in pairs({A=a,B=b}) do
            records[role]={stdout=path.join(work,count .. role .. ".log")}
            io.writefile(records[role].stdout,text,{encoding="binary"})
        end
        local reader=observations.open(ctx,core)
        local now=1000
        local ok,images=pcall(startup.await_contact_images,records,reader.read_lines,
            function() assert(not exit_at or now<exit_at,"client exited") end,
            function() return now end,function(ms) assert(ms>0);now=now+ms end,deadline or 100000)
        -- An open log handle would keep the case folder on Windows.
        assert(reader.close())
        assert(ok,images)
        return images,now-1000
    end
    local function expect(images,a,b)
        assert(images.A==a and images.B==b,"wrong contact images: " .. images.A .. "/" .. images.B)
    end

    local images,waited=wait(written,written)
    expect(images,"seen","seen");assert(waited==0,"waited after both images")

    images,waited=wait(written,"client_frame_readback_request kind=contact attempt=1\n" ..
        "client_frame_readback_write kind=contact bevy_frame=1\n" .. written:sub(1,-2))
    expect(images,"seen","missing");assert(waited==5000,"wait was not 5 s")

    images=wait("client_frame_readback_error kind=contact attempt=1/1 error=lost\n",written)
    expect(images,"missing","seen")

    images,waited=wait("","",1100)
    expect(images,"missing","missing");assert(waited==100,"wait passed the session deadline")

    assert(failed_for("client exited",pcall(wait,written,"",nil,1200)),"a client exit was hidden")
end

function check(ctx,id)
    local opt={rootdir=ctx.root,anonymous=true}
    if id=="worker-lifetime-disposal-host-only" then
        local worker=import("tools.pipeline.domains.daybreak.worker_completion",opt)
        local function disposal(host) return worker.check_disposal({hostPresent=true,hostAccounting=host}) end
        assert(disposal(drained_host()).ok,"drained Host without a worker refused disposal")
        refused(worker.check_teardown({hostPresent=true,hostAccounting=drained_host()}),"missing observed Host and worker starts")
        for _,change in ipairs({{"started",0,"missing observed Host start"},{"post_stop_job_empty",false,"emptiness unconfirmed"},
                {"cleanup_failed",true,"cleanup unresolved"},{"accounting_complete",false,"accounting incomplete"}}) do
            local host=drained_host();host[change[1]]=change[2]
            refused(disposal(host),change[3])
        end
        return true
    elseif id=="worker-lifetime-pending-quit" then
        pending_quit(ctx)
        pending_exit(ctx)
        return true
    elseif id=="worker-lifetime-hook-binding" then
        hook_binding(ctx)
        return true
    elseif id=="worker-lifetime-unspawned-role" or id=="worker-lifetime-partial-ticket" or
           id=="worker-lifetime-role-start-binding" or id=="worker-lifetime-role-holder-missing" or
           id=="worker-lifetime-role-holder-refusal" or id=="worker-lifetime-release-report" or
           id=="worker-lifetime-role-hold-record" or id=="worker-lifetime-contact-image-wait" then
        local work=path.join(ctx.root,".data/tmp/daybreak-unit-"..hash.uuid4():gsub("-",""))
        os.mkdir(work)
        if id=="worker-lifetime-unspawned-role" then
            local worker=import("tools.pipeline.domains.daybreak.worker_completion",opt)
            local role=path.join(work,"A")
            assert(worker.unspawned_role(role,nil),"role without output directory not treated as unspawned")
            os.mkdir(role)
            assert(not worker.unspawned_role(role,nil) and not worker.unspawned_role(role,{}),
                "role with an unexplained output directory treated as unspawned")
            assert(worker.unspawned_role(role,{[role]=true}),"recorded pre-start failure refused")
        elseif id=="worker-lifetime-partial-ticket" then
            local connection=import("tools.pipeline.domains.daybreak.connection",opt)
            local ticket=path.join(work,"issued-1.token")
            assert(not connection.ticket_complete(ticket,20),"missing ticket treated as complete")
            io.writefile(ticket,string.rep("t",10),{encoding="binary"})
            assert(not connection.ticket_complete(ticket,20),"partial ticket treated as complete")
            io.writefile(ticket,string.rep("t",20),{encoding="binary"})
            assert(connection.ticket_complete(ticket,20),"complete ticket refused")
        elseif id=="worker-lifetime-role-holder-missing" then
            role_holder_missing(ctx,work)
        elseif id=="worker-lifetime-role-holder-refusal" then
            role_holder_refusal(ctx,work)
        elseif id=="worker-lifetime-release-report" then
            release_report(ctx,work)
        elseif id=="worker-lifetime-role-hold-record" then
            role_hold_record(ctx,work)
        elseif id=="worker-lifetime-contact-image-wait" then
            contact_image_wait(ctx,work)
        else
            role_start(ctx,work)
        end
        os.rm(work)
        return true
    end
    local checker=import("tools.pipeline.domains.daybreak.worker_completion",opt)
    local reader=import("tools.pipeline.domains.launch.worker_lifetimes",opt)
    local bytes=import("core.base.bytes",{anonymous=true})
    local e=fixture()
    if id=="worker-lifetime-positive" then
        local checked=checker.check_lifetimes(e)
        assert(checked.ok and #checked.workers==1)
        local worker=checked.workers[1]
        assert(worker.pid==20 and worker.incarnation==1 and worker.startedRef=="worker#1" and
            worker.exitedRef=="worker#2" and worker.readyRef=="authority#3" and worker.shutdownRef=="authority#4")
        assert(checker.check_teardown({hostPresent=true,hostAccounting={accounting_complete=true,
            started=2,remaining={},held=false,cleanup_failed=false,post_stop_job_empty=true}}).ok)
    elseif id=="worker-lifetime-missing-start" then
        e.starts={};refused(checker.check_lifetimes(e),"missing independent")
    elseif id=="worker-lifetime-missing-exit" then
        e.processes[1].exitedRef=nil;refused(checker.check_lifetimes(e),"birth/association/clean exit")
    elseif id=="worker-lifetime-parent-mismatch" then
        e.processes[1].parentBirthId="101";refused(checker.check_lifetimes(e),"birth/association/clean exit")
    elseif id=="worker-lifetime-identity-mismatch" then
        e.stops["20/1"].workerPid=21;refused(checker.check_lifetimes(e),"matching original ready/shutdown")
    elseif id=="worker-lifetime-shutdown-order" then
        assert(checker.check_lifetimes(e).ok)
        for _,sequence in ipairs({e.starts["20/1"].sequence,e.starts["20/1"].sequence-1}) do
            e.stops["20/1"].sequence=sequence
            refused(checker.check_lifetimes(e),"matching original ready/shutdown")
        end
    elseif id=="worker-lifetime-process-order" then
        e.processes[1].startSequence=3;e.processes[1].exitSequence=4
        assert(checker.check_lifetimes(e).ok)
        for _,sequence in ipairs({e.processes[1].startSequence,e.processes[1].startSequence-1}) do
            e.processes[1].exitSequence=sequence
            refused(checker.check_lifetimes(e),"birth/association/clean exit")
        end
    elseif id=="worker-lifetime-missing-process" then
        e.processes={};refused(checker.check_lifetimes(e),"missing independent")
    elseif id=="worker-lifetime-duplicate-incarnation" then
        local second=fixture().processes[1]
        second.pid=21;second.birthId="300";second.startSequence=3;second.exitSequence=4
        second.startedRef="worker2#1";second.exitedRef="worker2#2"
        e.processes[2]=second
        refused(checker.check_lifetimes(e),"duplicate original worker lifetime")
    elseif id=="worker-lifetime-orphan-count" then
        e.stops["21/2"]={};refused(checker.check_lifetimes(e),"shutdown lacks independent lifetime")
    elseif id=="worker-lifetime-mixed-source" or id=="worker-lifetime-duplicate-sequence" then
        local second=fixture().processes[1]
        second.pid=21;second.birthId="300";second.incarnation=2
        second.startSequence=3;second.exitSequence=4
        second.startedRef="worker2#1";second.exitedRef="worker2#2"
        e.processes[2]=second
        e.starts["21/2"]={kind="workerReady",workerPid=21,incarnation=2,sequence=5,originalRef="authority#5"}
        e.stops["21/2"]={kind="workerShutdown",workerPid=21,incarnation=2,sequence=6,clean=true,originalRef="authority#6"}
        if id=="worker-lifetime-mixed-source" then second.sourceId="other-stream"
        else second.startSequence=1 end
        refused(checker.check_lifetimes(e),id=="worker-lifetime-mixed-source" and "different original" or "duplicate original worker process event")
    elseif id=="worker-lifetime-cancelled-completion" then
        -- Valid ordinary completion first, so cancellation is the only changed fact.
        local function capture() return {capture_end={droppedRecords=0,written=1,attempted=1}} end
        local c={mode="EarlyMovement",interrupted=false,sessionCancelled=false,executed=true,verified=false,plan={},
            records={Host={pid=10,birthId="100",authority_end={complete=true,stopComplete=true,droppedRecords=0,incompleteTicks=0}},
                A=capture(),B=capture()},finished={Host=true,A=true,B=true},closedRoles={},workerOccurrences={[20]="authority#3"},workerEvidence=e}
        for _,role in ipairs({"Host","A","B"}) do c.closedRoles[role]={code=0,cancelled=false,timed_out=false} end
        assert(checker.check_completion(c).ok)
        c.sessionCancelled=true;refused(checker.check_completion(c),"original session cancelled")
    elseif id=="worker-lifetime-failed-cleanup" then
        refused(checker.check_teardown({hostPresent=true,hostAccounting={accounting_complete=true,
            started=2,remaining={},held=false,cleanup_failed=true,post_stop_job_empty=true}}),"cleanup unresolved")
    else
        local raw='{"event":"started"}\n{"event":"exited"}\n'
        local pin=hash.sha256(bytes.new(raw)):upper()
        local original_first,original_last=reader.retained_pair(raw,pin)
        assert(original_first=='{"event":"started"}' and original_last=='{"event":"exited"}')
        local changed=raw
        if id=="worker-lifetime-raw-changed" then
            changed=raw:gsub("started","altered")
            assert(#changed==#raw and changed~=raw,"digest control must change bytes at the same length")
        elseif id=="worker-lifetime-raw-partial" then changed=raw:sub(1,-2)
        elseif id=="worker-lifetime-raw-extra" then changed=raw.."{}\n"
        else assert(id=="worker-lifetime-raw-valid","unknown lifetime case") end
        if id=="worker-lifetime-raw-partial" or id=="worker-lifetime-raw-extra" then
            -- Isolate framing/count refusal from digest mismatch.
            pin=hash.sha256(bytes.new(changed)):upper()
        end
        local ok,first,last=pcall(reader.retained_pair,changed,pin)
        if id=="worker-lifetime-raw-valid" then
            assert(ok and first=='{"event":"started"}' and last=='{"event":"exited"}')
        else assert(not ok and tostring(first):find("Incomplete or changed worker observation",1,true),
            "expected retained byte/framing refusal missing") end
    end
    return true
end
