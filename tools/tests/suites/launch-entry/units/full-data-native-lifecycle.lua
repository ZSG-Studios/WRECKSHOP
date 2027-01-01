-- Private proposal. Direct native fixture peer, never a Host adapter.
local pipe = import("core.base.pipe", {anonymous=true})
local process = import("core.base.process", {anonymous=true})
local bytes = import("core.base.bytes", {anonymous=true})
local pcall = import("lib.lua.pcall", {anonymous=true})

local function fresh(pathname)
    assert(not os.exists(pathname) and not os.islink(pathname),"fixture destination already exists")
end

local function owned_workspace(ctx,row,work)
    local base=path.join(ctx.root,".data/validation/verification")
    local relative=path.relative(work,base):gsub("\\","/")
    local run,selection,case=relative:match("^([^/]+)/([^/]+)/([^/]+)$")
    assert(run and #run==36 and run:sub(9,9)=="-" and run:sub(14,14)=="-" and
        run:sub(19,19)=="-" and run:sub(24,24)=="-" and selection:match("^[1-9]%d*%-launch%-entry$") and
        case==row.id and path.join(base,run,selection,case)==work,"unowned verification workspace")
    local digits=run:gsub("-","")
    assert(#digits==32 and digits:match("^[%da-fA-F]+$"),"invalid verification identity")
    -- Two decimal positions per hex digit keep the full UUID without truncation.
    local numeric=digits:gsub(".",function(ch) return string.format("%02d",tonumber(ch,16)) end)
    return run,selection,numeric
end

local function budget(deadline)
    local remaining=deadline-os.mclock()
    assert(remaining>0,"fixture wait ended")
    return remaining
end

local function cleanup_budget(owner)
    if not owner.cleanupDeadline then owner.cleanupDeadline=os.mclock()+2000 end
    return budget(owner.cleanupDeadline)
end

local function close_owned(owner,handle,wrapped)
    assert(handle and not owner.closed[handle],"original close requires an open endpoint")
    assert(not owner.closeUnconfirmed,"prior original close is uncertain")
    owner.closeUnconfirmed=true
    local function verify_close()
        assert(type(handle._close)=="function" and handle:cdata()~=nil,"expected open original")
        assert(handle:close()==nil and handle:cdata()==nil,"original close unconfirmed")
    end
    if wrapped then coroutine.wrap(verify_close)() else verify_close() end
    owner.closed[handle]=true
    owner.closeUnconfirmed=false
end

local function acquire_pair(owner,mode)
    local first,second=pipe.openpair(mode,8192)
    if first then table.insert(owner.endpoints,first) end
    if second then table.insert(owner.endpoints,second) end
    assert(first and second,"fixture pipe acquisition failed")
    return first,second
end

local function send(owner,value,check)
    check()
    local buffer=bytes(value)
    local timeout=math.max(1,math.floor(check()))
    table.insert(owner.inputs,buffer)
    owner.boundary="in-flight"
    owner.writeUnconfirmed=true
    assert(owner.writer:write(buffer,{block=true,timeout=timeout})==#value,
        "fixture command incomplete")
    owner.writeUnconfirmed=false
end

local function pump(owner,check)
    check()
    for _,stream in ipairs(owner.streams) do
        if not stream.eof then
            check()
            owner.transportUnconfirmed=true
            local count,detail=stream.reader:read(stream.buffer,4097,{block=false})
            assert(type(count)=="number" and not(count<0 and detail~=nil),"original read failed")
            if count<0 then
                stream.eof=true
                stream.eofPhase="before-terminal-observation"
            elseif count>0 then
                stream.raw=stream.raw..stream.buffer:str(1,count)
                assert(#stream.raw<=stream.limit,"original output exceeded fixture budget")
            end
            owner.transportUnconfirmed=false
        end
    end
end

local function expect(owner,value,check)
    local output=owner.streams[1]
    while #output.raw<#value do
        assert(not output.eof,"original EOF before expected response")
        pump(owner,check)
        if #output.raw<#value then os.sleep(1) end
    end
    assert(output.raw==value,"original response differs")
    output.raw=""
end

local function observe_terminal(owner,check)
    while not owner.terminal do
        pump(owner,check)
        check()
        owner.waitUnconfirmed=true
        local state,code=coroutine.wrap(function() return owner.child:wait(0) end)()
        assert(state==0 or state==1,"original wait failed")
        if state==1 then
            owner.terminal=code
            assert(type(code)=="number","original terminal status unavailable")
        else
            os.sleep(1)
        end
        owner.waitUnconfirmed=false
    end
end

local function finish(owner,wait_budget,drain)
    assert(not owner.spawnUnconfirmed and not owner.writeUnconfirmed and not owner.transportUnconfirmed and
        not owner.closeUnconfirmed and not owner.waitUnconfirmed,"original ownership is uncertain")
    if owner.child then
        observe_terminal(owner,wait_budget)
        local qualified,_,family=drain.completion(owner.terminal)
        owner.qualified,owner.family=qualified,family
        assert(owner.qualified,"native terminal was not qualified")
        -- Once the original terminal is qualified, finish bounded closure
        -- independently of ordinary cancellation.
        cleanup_budget(owner)
        owner.transportUnconfirmed=true
        local drained=pcall(drain.after_terminal,owner.streams,function() cleanup_budget(owner) end,function(endpoint)
            cleanup_budget(owner)
            close_owned(owner,endpoint,false)
        end,owner.qualified)
        for _,stream in ipairs(owner.streams) do
            if stream.eof and not stream.eofPhase then stream.eofPhase="after-terminal-observation" end
        end
        assert(drained,"original terminal drain unconfirmed")
        owner.transportUnconfirmed=false
        cleanup_budget(owner)
        close_owned(owner,owner.child,true)
    end
    for _,endpoint in ipairs(owner.endpoints) do
        if not owner.closed[endpoint] then
            cleanup_budget(owner)
            close_owned(owner,endpoint,false)
        end
    end
    owner.completed=true
end

local function safe_cleanup(owner,drain)
    assert(not owner.spawnUnconfirmed and not owner.writeUnconfirmed and not owner.transportUnconfirmed and
        not owner.closeUnconfirmed and not owner.waitUnconfirmed and owner.qualified~=false,
        "original ownership is uncertain")
    local function check() return cleanup_budget(owner) end
    check()
    if owner.child and not owner.terminal then
        if owner.boundary=="ready" or owner.boundary=="submitted" then
            assert(owner.closed[owner.input] and owner.streams[1].raw=="","original idle boundary not established")
            if not owner.closed[owner.writer] then close_owned(owner,owner.writer,false) end
            owner.boundary="request-eof"
        elseif owner.boundary=="result-received" then
            -- Acknowledge already matched bytes only. No new fixture work.
            send(owner,"ResultDrained\n",check)
            owner.boundary="result-acknowledged"
        else
            assert(owner.boundary=="request-eof" or owner.boundary=="result-acknowledged",
                "no supported cooperative boundary")
        end
    end
    finish(owner,check,drain)
end

function run(ctx,row,spec,work)
    local normal=row.id=="full-data-normal-ack-drain"
    assert((normal or row.id=="full-data-ready-eof-drain") and row.id==spec.id and
        spec.kind=="native-full-data-lifecycle","wrong Full fixture")
    assert(ctx.name=="launch-entry" and (ctx.scope=="case" or ctx.scope=="suite") and ctx.offline==true and
        ctx.host=="windows" and ctx.target=="windows" and ctx.host_arch=="x86_64" and
        ctx.target_arch=="x86_64" and not ctx.slot and not ctx.data_root and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
        "primary Windows x64 offline verification required")
    local workspace,selection,numeric=owned_workspace(ctx,row,work)
    assert(not ctx.native_full_data_fixture_custody,"previous fixture ownership still retained")
    local opt={rootdir=ctx.root,anonymous=true}
    local build=import("tools.pipeline.core.build",opt)
    local data=import("tools.pipeline.core.data",opt)
    local drain=import("tools.pipeline.domains.daybreak.pipe_drain",opt)
    local job=table.copy(ctx)
    job.work_dir=work
    local env=build.env(job)
    local image=path.join(ctx.root,".data/build/live/server/wreckshop.exe")
    local helperHash="2F0F32F87BBDA5B23281539B7357C697E224C07E11FFFE8E50248EF15BE074C0"
    local sidecarHash="F5C5554371B17066EEFDD39B547DFC4025E26CEEB4B88E874BF0F10AF27C2BE5"
    local imageHash="A1EC384817EB90EFDBAD911E04CFA5A9AC619F09497614F05FEE3CC1F1AC9E9D"
    local selected=build.private_role(job,env,image,helperHash)
    local expectedHelper=path.join(path.directory(image),"wreckshop-private-files.exe")
    assert(selected.path==expectedHelper and selected.sha256==helperHash and selected.receiptSha256==sidecarHash and
        env.files.file_hash(expectedHelper)==helperHash and env.files.file_hash(image)==imageHash and
        env.files.file_hash(image..".build.json")==sidecarHash,"fixture helper publication differs")

    local parent=ctx.root
    for _,part in ipairs({".data","testing","experiences","movement","multiplayer"}) do
        parent=path.join(parent,part)
        assert(os.isdir(parent) and not os.islink(parent),"non-ordinary fixture ancestor")
    end
    local leaf="2027-01-01_19-47-28_"..numeric.."-s1-full"..(normal and "1" or "2")
    local root=path.join(parent,leaf)
    local stage=path.join(root,"stage")
    local movement=path.join(stage,"movement")
    local request=path.join(root,"full-display-request.json")
    local result=path.join(root,"full-display-result.json")
    local evidence=path.join(work,"native-full-data-observation.json")
    local locks=path.join(ctx.root,".data/locks")
    assert(os.isdir(locks) and not os.islink(locks),"invalid fixture claim directory")
    local claim=path.join(locks,"native-full-data-lifecycle.lock")
    local pending=path.join(locks,"native-full-data-lifecycle.pending.json")
    return env.files.exclusive(claim,function()
        assert(ctx.cancelled()==false,"fixture cancelled")
        fresh(root); fresh(evidence); fresh(pending)
        for _,dir in ipairs({root,stage,movement}) do
            fresh(dir)
            os.mkdir(dir)
            assert(os.isdir(dir) and not os.islink(dir),"fixture directory creation failed")
        end
        fresh(request);fresh(result)
        local facts={schemaVersion=1,result="fail",case=row.id,stage="initial",verification=workspace,
            selection=selection,fixture=leaf,helperSha256=helperHash,roleReceiptSha256=sidecarHash}
        data.write(pending,{schemaVersion=1,verification=workspace,selection=selection,fixture=leaf,case=row.id})
        local pendingHash=env.files.file_hash(pending)
        local owner={endpoints={},closed={},inputs={},boundary="acquiring"}
        ctx.native_full_data_fixture_custody=owner
        local ok=pcall(function()
            local deadline=os.mclock()+10000
            local function check()
                assert(ctx.cancelled()==false,"fixture cancelled")
                return budget(deadline)
            end
            facts.stage="native-acquisition"
            check()
            local input,writer=acquire_pair(owner,"BA")
            check()
            local outputReader,outputWriter=acquire_pair(owner,"AB")
            check()
            local errorReader,errorWriter=acquire_pair(owner,"AB")
            owner.input,owner.writer=input,writer
            owner.streams={
                {reader=outputReader,writer=outputWriter,buffer=bytes(4097),raw="",limit=8192,eof=false},
                {reader=errorReader,writer=errorWriter,buffer=bytes(4097),raw="",limit=512,eof=false}}
            local childEnv={}
            for key,value in pairs(env.envs) do table.insert(childEnv,key.."="..value) end
            table.sort(childEnv)
            check()
            owner.spawnUnconfirmed=true
            owner.child=assert(process.openv(selected.path,{"--full-data"},{
                curdir=movement,envs=childEnv,stdin=input,stdout=outputWriter,stderr=errorWriter}))
            owner.spawnUnconfirmed=false
            close_owned(owner,input,false)
            expect(owner,"ready\n",check)
            owner.boundary="ready"
            facts.readyObserved=true
            facts.stage="ready"
            if normal then
                local submitted,returned="fixture request bytes","fixture result bytes"
                send(owner,"Submit "..#submitted.."\n"..submitted.."\n",check)
                expect(owner,"submitted\n",check)
                owner.boundary="submitted"
                facts.submittedObserved=true
                assert(io.readfile(request,{encoding="binary"})==submitted,"fixture request bytes differ")
                fresh(result)
                check()
                io.writefile(result,returned,{encoding="binary"})
                assert(io.readfile(result,{encoding="binary"})==returned,"fixture result write failed")
                facts.fixtureWriterClosed=true
                send(owner,"ReadClosed\n",check)
                expect(owner,"result "..#returned.."\n"..returned,check)
                owner.boundary="result-received"
                facts.exactResultObserved=true
                send(owner,"ResultDrained\n",check)
                owner.boundary="result-acknowledged"
            else
                check()
                close_owned(owner,writer,false)
                owner.boundary="request-eof"
            end
            facts.stage="native-terminal-and-drain"
            finish(owner,check,drain)
            facts.stage="verify"
            assert(owner.streams[1].eof and owner.streams[2].eof and owner.streams[1].raw=="","original stdout closure differs")
            if normal then
                assert(owner.terminal==0 and owner.family=="zero" and owner.streams[2].raw=="","normal native terminal differs")
                assert(io.readfile(request,{encoding="binary"})=="fixture request bytes" and
                    io.readfile(result,{encoding="binary"})=="fixture result bytes","fixture files changed after handback")
            else
                local expected="private-file-failure:invocation\nnative private file worker refused; evidence preserved\n"
                assert(owner.terminal==40 and owner.family=="native-error-reported" and owner.streams[2].raw==expected,
                    "qualified idle EOF terminal differs")
                fresh(request);fresh(result)
            end
            assert(ctx.cancelled()==false,"fixture cancelled")
            facts.stage="complete"
        end)
        if not ok then facts.firstFailureStage=facts.stage end
        if not owner.completed then
            facts.cleanupAttempted=true
            pcall(safe_cleanup,owner,drain)
        end
        facts.nativeCode=owner.terminal
        facts.terminalObserved=type(owner.terminal)=="number"
        facts.terminalQualified=owner.qualified==true
        facts.terminalFamily=owner.family
        facts.stdoutEof=owner.streams and owner.streams[1].eof==true or false
        facts.stderrEof=owner.streams and owner.streams[2].eof==true or false
        facts.stdoutEofPhase=owner.streams and owner.streams[1].eofPhase or nil
        facts.stderrEofPhase=owner.streams and owner.streams[2].eofPhase or nil
        facts.childClosed=owner.child and owner.closed[owner.child]==true or false
        facts.endpointsClosed=owner.completed==true
        facts.spawnUnconfirmed=owner.spawnUnconfirmed==true
        facts.waitUnconfirmed=owner.waitUnconfirmed==true
        facts.writeUnconfirmed=owner.writeUnconfirmed==true
        facts.transportUnconfirmed=owner.transportUnconfirmed==true
        facts.closeUnconfirmed=owner.closeUnconfirmed==true
        local retired=false
        if owner.completed then
            -- Retire only this invocation's transient guard after original closure.
            retired=pcall(function()
                assert(not os.islink(pending) and env.files.file_hash(pending)==pendingHash,"fixture custody marker changed")
                os.rm(pending)
                fresh(pending)
            end)
            if retired then ctx.native_full_data_fixture_custody=nil
            elseif not facts.firstFailureStage then facts.firstFailureStage="custody-marker-retirement" end
        end
        facts.custody=retired and "closed" or "retained"
        facts.result=ok and retired and "pass" or "fail"
        data.write(evidence,facts)
        assert(facts.result=="pass","native Full-data fixture failed; original observation retained")
        return facts
    end)
end
