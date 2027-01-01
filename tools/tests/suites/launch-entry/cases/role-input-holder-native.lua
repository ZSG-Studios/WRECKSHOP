local function check_holder_exits_during_wait(ctx,work)
    local source=path.join(ctx.root,"tools/pipeline/domains/launch/native/holder.lua")
    local prelude=[[
local original_import=import
function fixture_open(fixtures)
    local os = {getpid=os.getpid,mclock=function() return 0 end}
    local function import(name,options)
        return fixtures[name] or original_import(name,options)
    end
    local open
]]
    local suffix="\nreturn open\nend\n"
    local copy=path.join(work,"holder_wait_fixture.lua")
    assert(not os.exists(copy),"holder wait fixture already exists")
    io.writefile(copy,prelude..io.readfile(source)..suffix)
    local client=import("holder_wait_fixture",{rootdir=work,anonymous=true,nocache=true})
    local requests,waits,exited=0,0,false
    local closed={}
    local function close_handle(name)
        return function() closed[name]=(closed[name] or 0)+1 end
    end
    local writer={close=close_handle("writer"),write=function(_,line)
        requests=requests+1
        assert(line:str(1,line:size())=="check 1\n","unexpected holder request")
        return line:size()
    end}
    local reader={close=close_handle("reader"),read=function() return 0 end,wait=function(_,events,ms)
        assert(events==1 and ms>0 and ms<=100,"expected a bounded pending pipe wait")
        assert(requests==1 and not exited,"holder must exit during the unanswered request")
        waits=waits+1
        exited=true
        return 0
    end}
    local child={close=close_handle("child"),wait=function(_,ms)
        assert(ms==0,"holder exit must be observed without another blocking wait")
        return exited and 1 or 0
    end,kill=function() error("fixture holder already exited") end}
    local open_fixture=client.fixture_open({
        ["core.base.pipe"]={EV_READ=1,openpair=function(mode)
            if mode=="BA" then return {close=close_handle("input")},writer end
            assert(mode=="AB","unexpected holder pipe mode")
            return reader,{close=close_handle("output")}
        end},
        ["core.base.process"]={openv=function() return child end},
        ["core.base.scheduler"]={co_running=function() return true end},
    })
    local holder=open_fixture({root=work},"fixture-only")
    assert(holder.check()==false and holder.reason=="holder exited without an answer",
        "in-flight holder exit did not refuse the request")
    assert(holder.check()==false and requests==1 and waits==1,
        "in-flight holder exit was not retained")
    assert(holder.close() and holder.close(),"holder close failed")
    for _,name in ipairs({"input","writer","reader","output","child"}) do
        assert(closed[name]==1,"holder handle was not closed exactly once: "..name)
    end
end

-- The real native holder, through its Lua client and the real role check. The
-- package is synthetic. Sources, toolchain and Git inputs are the checkout's own
-- and are only opened, never written.
function check(ctx,row,spec,work)
    assert(ctx.name=="launch-entry" and ctx.offline==true and ctx.host=="windows" and not ctx.slot and
        not ctx.data_root and row.id=="role-input-holder-native" and spec.id==row.id and
        spec.kind=="native-role-input-holder","selected native holder case required")
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local process=import("tools.pipeline.domains.launch.process",opt)
    local private=import("tools.pipeline.domains.build.private_files",opt)
    local client=import("holder",{rootdir=path.join(ctx.root,"tools/pipeline/domains/launch/native"),anonymous=true})
    local json=import("core.base.json",{anonymous=true})
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local verify=import("tools.pipeline.core.verification_sources",opt)
    local ordinary={host="windows",target="windows",host_arch="x86_64",target_arch="x86_64",offline=true}
    for _,suite in ipairs({"native-rust-server","native-rust-client","native-rust-client-inline",
                           "native-rust-trial-client","native-rust-trial-server"}) do
        assert(verify.receipt_holder_eligible(ordinary,suite,"suite"),"ordinary harness hold unavailable: "..suite)
        assert(not verify.receipt_holder_eligible(ordinary,suite,"case"),"focused harness hold admitted: "..suite)
    end
    for _,suite in ipairs({"native-rust-worker-check","native-rust-worker-trace",
                           "launch-trial-rust","native-rust-worker-cli","native-world"}) do
        assert(not verify.receipt_holder_eligible(ordinary,suite,"suite"),"unrelated harness hold admitted: "..suite)
    end
    for key,value in pairs({host="linux",target="linux",host_arch="arm64",target_arch="arm64",offline=false,
                            diagnostic=true,slot="fixture",data_root="fixture",compact_role_publication_sha256="pin"}) do
        local altered=table.copy(ordinary)
        altered[key]=value
        assert(not verify.receipt_holder_eligible(altered,"native-rust-client","suite"),
               "ineligible harness hold admitted: "..key)
    end
    local job=table.copy(ctx)
    job.work_dir,job.launch_record=work,{processes=data.array()}
    local image=process.prepare(job)
    local env=table.copy(process.environment(job))
    env.output=path.join(work,"output")
    local function writable(file) return (pcall(function() io.open(file,"ab"):close() end)) end

    check_holder_exits_during_wait(ctx,work)

    -- The client alone, on a synthetic tree.
    local tree,later=path.join(work,"tree"),path.join(work,"later")
    local source=path.join(tree,"source")
    os.mkdir(tree);io.writefile(source,"original")
    local open={}
    local function holder()
        local value=client.open(job,image)
        table.insert(open,value)
        return value
    end
    -- The exact failure text stays in the local observation. It changes no verdict.
    local data=import("tools.pipeline.core.data",opt)
    local step,refusal="open",nil
    local function record(part,problem,reason)
        data.write(path.join(work,"role-holder-observation.json"),{schemaVersion=1,result="observations-only",
            part=part,step=step,error=tostring(problem),refusal=refusal,holder=reason})
    end
    local direct,problem=pcall(function()
        local value=holder()
        step="hold"
        value.hold("tree",tree);value.hold("file",source);value.hold("absent",later)
        step="first-checks"
        assert(value.check() and value.check(),"unchanged inputs not confirmed")
        step="held-write"
        assert(not writable(source),"held file writable")
        step="added-source"
        io.writefile(path.join(tree,"added"),"new")
        assert(not value.check() and not value.check(),"added source accepted")
        step="close"
        value.close()
        assert(writable(source),"closed holder kept the file")
        step="harness-receipt-hold"
        local rust=import("tools.pipeline.domains.backlog.rust",opt)
        local digest=env.files.file_hash(source)
        for _,mode in ipairs({"between","returned","failed","cancelled"}) do
            local trial,stop,count=table.copy(job),false,0
            trial.cancelled=function() return stop or job.cancelled() end
            local ok,err=pcall(rust.with_held_harness,trial,env,source,digest,function(check)
                check()
                assert(not writable(source),"held harness writable")
                count=1
                if mode=="between" or mode=="returned" then
                    io.writefile(path.join(tree,"change-"..mode),"x")
                end
                if mode=="failed" then raise("injected receipt failure") end
                if mode=="returned" then return true end
                stop=mode=="cancelled"
                check()
                count=2
            end)
            local message=tostring(err)
            local why=({failed="injected receipt failure",cancelled="Rust receipt publication cancelled",
                        between="held role inputs changed or holder lost"})[mode]
            local drift = mode=="between" or mode=="returned"
            assert(not ok and count==1 and not env.role_start and writable(source) and
                   (message:find("Rust harness end hold",1,true)~=nil)==drift and
                   (not why or message:find(why,1,true)),"lost harness hold or primary failure missed: "..mode)
        end
        step="harness-receipt-stale-image"
        io.writefile(source,"replaced")
        local entered=false
        local ok,err=pcall(rust.with_held_harness,job,env,source,digest,function() entered=true end)
        assert(not ok and not entered and writable(source) and
               tostring(err):find("Rust harness changed before held receipts",1,true) and
               tostring(err):find("Rust harness end digest",1,true),"same-length stale harness accepted or retained")
        io.writefile(source,"original")
        local result=rust.with_held_harness(job,env,source,digest,function(check)
            check()
            check()
            return "intact"
        end)
        assert(result=="intact" and not env.role_start and writable(source),"unchanged harness refused or retained")
        step="absent-input"
        value=holder()
        value.hold("absent",later)
        assert(value.check(),"absent input not confirmed")
        io.writefile(later,"appeared")
        assert(not value.check(),"appeared input accepted")
        step="outside-task"
        value=holder()
        value.hold("file",source)
        -- A plain coroutine is not a scheduler task, so it could never collect
        -- the answer. The refusal sends nothing and is not final here: the same
        -- holder still answers in the task. Finality is the caller's.
        local outside=coroutine.wrap(function() return value.check() end)()
        assert(outside==false and value.reason=="check outside a scheduler task",
            "check outside a scheduler task was not refused at once")
        assert(value.check(),"refusal outside a task lost the holder")
        step="refused-input"
        value=holder()
        value.hold("file",path.join(work,"missing"))
        assert(not value.check() and not value.check(),"refused holder answered")
    end)
    local reason=open[#open] and open[#open].reason
    for _,value in ipairs(open) do
        local closed,failure=pcall(value.close)
        if not closed then problem=tostring(problem).."; close: "..tostring(failure);direct=false end
    end
    if not direct then record("client",problem,reason) end
    assert(direct,"real holder client refused its expected behaviour")

    -- The role check on a synthetic published server.
    local folder=path.join(env.output,"live","server")
    local program=path.join(folder,"wreckshop"..env.exe_suffix)
    local worker=path.join(folder,"wreckshop-worker"..env.exe_suffix)
    local sibling=path.join(folder,"wreckshop-private-files"..env.exe_suffix)
    os.mkdir(folder)
    for _,file in ipairs({program,worker,sibling}) do io.writefile(file,"synthetic "..path.filename(file)) end
    local package={role="server",trial=false,target=env.target_triple,features="server",
        program=env.files.file_hash(program),worker=env.files.file_hash(worker),
        inputsSha256=private.role_inputs(job,env),privateHelper=private.identity(job,env,sibling)}
    json.savefile(program..".build.json",package)
    local function verified()
        local ok,failure=pcall(private.role,job,env,program)
        if not ok then refusal=tostring(failure) end
        return ok
    end
    local check_ms
    step,refusal="role-holder",nil
    local passed,role_problem=pcall(function()
        private.begin_role_start(job,env)
        assert(env.role_start,"prepared supervisor gave no holder")
        step="held-verification"
        assert(verified() and verified(),"unchanged package refused under the holder")
        step="held-inputs"
        assert(private.held_program(env,program)==package.program,"held program digest differs")
        for _,file in ipairs({program,worker,sibling,program..".build.json",path.absolute(env.rustc,ctx.root),
                path.absolute(env.linker,ctx.root),path.join(ctx.root,"Cargo.toml"),path.join(ctx.root,".git","index")}) do
            assert(not writable(file),"role input writable after the full check: "..file)
        end
        -- Added files under these trees are shown on the synthetic tree above;
        -- the checkout itself is never written.
        for _,folder in ipairs({"game","engine"}) do
            assert(env.role_start.seen[path.join(ctx.root,folder)],"source tree not watched: "..folder)
        end
        step="replacement-comparison"
        private.begin_role_start(job,env)
        assert(verified(),"replacement comparison refused unchanged sources")
        step="twenty-checks"
        local started=os.mclock()
        for _=1,20 do assert(env.role_start.holder.check(),"unchanged inputs not confirmed") end
        check_ms=os.mclock()-started
        step="killed-holder"
        env.role_start.holder.kill()
        -- Refused for the lost hold, not for any other failure.
        local function lost(...)
            local ok,problem=pcall(...)
            if not ok then refusal=tostring(problem) end
            return not ok and tostring(problem):find("held role inputs changed or holder lost",1,true)~=nil
        end
        assert(lost(private.role,job,env,program) and lost(private.role,job,env,program),"killed holder accepted")
        assert(lost(private.confirm_role_start,env),"start confirmed with a dead holder")
    end)
    local role_reason=env.role_start and env.role_start.holder.reason
    local released,release_problem=pcall(private.end_role_start,env)
    if not (passed and released) then
        record("role",passed and release_problem or role_problem,role_reason)
    end
    assert(passed and released,"held role check refused its expected behaviour")
    for _,file in ipairs({program,worker,sibling,program..".build.json"}) do
        assert(writable(file),"released input still held: "..file)
    end
    assert(verified(),"complete check without a holder refused the package")
    -- Sleeping out a timer tick before each answer took 312 ms for the twenty.
    -- This limit only guards against returning to that wait. It does not show
    -- that the reconnect fits 110 ms: six checks at 10 ms and the ticket check
    -- at about 62 ms are already 122. Read the reported number.
    assert(check_ms<200,"twenty holder checks took " .. tostring(check_ms) .. " ms")
    return {result="pass",realHolder=true,releasedAll=true,twentyChecksMs=check_ms}
end
