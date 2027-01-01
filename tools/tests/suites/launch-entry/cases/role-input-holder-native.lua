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
    local job=table.copy(ctx)
    job.work_dir,job.launch_record=work,{processes=data.array()}
    local image=process.prepare(job)
    local env=table.copy(process.environment(job))
    env.output=path.join(work,"output")
    local function writable(file) return (pcall(function() io.open(file,"ab"):close() end)) end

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
