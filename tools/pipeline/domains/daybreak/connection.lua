-- Private local-session custody. Only validated native control receipts are public.
local pcall = import("lib.lua.pcall", {anonymous=true})
local pipe = import("core.base.pipe", {anonymous=true})
local process = import("core.base.process", {anonymous=true})
local bytes = import("core.base.bytes", {anonymous=true})

local function pin(s)
    return type(s)=="string" and #s==64 and s:match("^[0-9A-F]+$")
end
local function ordinary(file)
    assert(path.is_absolute(file) and not file:find("%z") and not file:find("$(",1,true),"nonordinary private path")
    local p=file
    while p~=path.directory(p) do
        assert(not os.islink(p),"redirected private path")
        p=path.directory(p)
    end
    return file
end
local function digest(raw) return hash.sha256(bytes.new(raw)):upper() end

-- Expected helper identity must originate in the independently reviewed setup.
-- Build's receipt/source/target verification does not supply that expected value.
function open(ctx,e,server,expected,deadline,original)
    assert(ctx.host=="windows" and not ctx.slot and pin(expected) and type(deadline)=="number",
           "invalid primary private session")
    local build=import("tools.pipeline.core.build",{rootdir=ctx.root,anonymous=true})
    local native=import("tools.pipeline.domains.launch.process",{rootdir=ctx.root,anonymous=true})
    local tracked, issued, ordinal, closed = {},0,{A=0,B=0},false
    local originals,expected_roles,uncertain={},{},{}
    local request_deadline,cleanup_end,capability
    local cleaning=false
    local qualification,control_exercise,controls,control_failed=nil,nil,0,false
    local pending_replies={}
    assert(original and pin(original.image) and pin(original.receipt),"missing original provisioning identity")
    local original_image,original_receipt,original_exercise=original.image,original.receipt,original.exercise
    assert(not original_exercise or original_exercise=="FullDisplay" or original_exercise=="AddonDenial","invalid original reviewed control case")
    local original_root,original_work,original_server=ctx.root,ctx.work_dir,server
    local private_build=import("tools.pipeline.domains.build.private_files",{rootdir=ctx.root,anonymous=true})
    local identity=import("tools.pipeline.domains.gameplay.session.identity",{rootdir=ctx.root,anonymous=true})
    local json=import("core.base.json",{anonymous=true})
    local core=import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local lossless=identity.codec(path.join(ctx.root,"tools/pipeline/domains/gameplay"),core)
    local original_envs={};for key,value in pairs(e.envs) do original_envs[key]=value end
    local identity_ctx={root=ctx.root}
    local identity_env={host=e.host,exe_suffix=e.exe_suffix,target_triple=e.target_triple,
        files=e.files,rustc=e.rustc,linker=e.linker}
    -- Passive, same-clock, anonymous boundaries. These rows contain no
    -- private paths, command operands, payloads, identities or exception text.
    -- An unfinished row identifies the last observed boundary, not its cause.
    local function diagnostic(kind,parent)
        local record=ctx.launch_record
        if type(record)~="table" then return end
        if record.daybreakOperations==nil then record.daybreakOperations=core.array() end
        if type(record.daybreakOperations)~="table" then return end
        local row={schemaVersion=1,ordinal=#record.daybreakOperations+1,kind=kind,
            clock="xmake-os.mclock-ms",enteredMs=os.mclock(),status="entered",phases=core.array()}
        if parent then row.parentOrdinal=parent.ordinal end
        table.insert(record.daybreakOperations,row)
        return row
    end
    local function phase(row,name,status)
        if not row then return end
        row.stage=name;row.stageStatus=status
        table.insert(row.phases,{stage=name,status=status,atMs=os.mclock()})
    end
    local function returned(row)
        if row then row.status="returned";row.returnedMs=os.mclock() end
    end
    local root=ordinary(path.join(ctx.work_dir,"connection"))
    local work=ordinary(path.join(ctx.work_dir,"connection-work"))
    assert(not os.exists(root) and not os.exists(work),"preserving prior private session")
    local label="live-"..hash.uuid4():gsub("-",""):lower()
    assert(#label<=40 and label:match("^[a-z0-9%-]+$"),"invalid fresh session label")
    local session=path.join(work,".data/tmp/connect-"..label)
    local function budget()
        local limit=cleaning and cleanup_end or (request_deadline and math.min(deadline,request_deadline) or deadline)
        assert(not closed and (cleaning or not ctx.cancelled()) and os.mclock()<limit,"private session deadline or cancellation")
        return math.max(1,math.min(10000,math.floor(limit-os.mclock())))
    end
    local function same_identity(observed,retained)
        for _,key in ipairs({"file","target","sha256","inputsSha256","manifestSha256","lockSha256","compilerSha256","linkerSha256"}) do
            assert(observed[key]==retained[key],"original cleanup helper identity changed")
        end
    end
    local function binding()
        budget()
        assert(ctx.root==original_root and ctx.work_dir==original_work and server==original_server and
            original.image==original_image and original.receipt==original_receipt and
            hash.sha256(server):upper()==original_image,"original provisioning image changed")
        if cleaning then
            -- Cleanup consumes only the successful original handoff. This is a
            -- read-only identity comparison, never another admission after cancel.
            assert(capability and e.files.file_hash(server..".build.json")==original_receipt and
                e.files.file_hash(capability.worker)==capability.workerSha256,"original cleanup custody changed")
            same_identity(private_build.identity(identity_ctx,identity_env,capability.selected.path),capability.identity)
            return capability.selected
        end
        local selected=build.private_role(ctx,e,server,expected)
        assert(selected.receiptSha256==original_receipt,"original provisioning receipt changed")
        local observed=private_build.identity(identity_ctx,identity_env,selected.path)
        assert(observed.sha256==expected and observed.sha256==selected.sha256,"original helper handoff differs")
        if capability then
            assert(selected.path==capability.selected.path and selected.receiptSha256==capability.selected.receiptSha256,
                "original helper handoff replaced")
            same_identity(observed,capability.identity)
        else
            local envs={};for key,value in pairs(selected.envs) do envs[key]=value end
            local worker=path.join(path.directory(server),"wreckshop-worker"..e.exe_suffix)
            capability={selected={path=selected.path,sha256=selected.sha256,receiptSha256=selected.receiptSha256,envs=envs},
                identity=observed,worker=worker,workerSha256=e.files.file_hash(worker)}
        end
        return capability.selected
    end
    local function own(file)
        ordinary(file)
        assert(file==root or file:sub(1,#root+1)==root..path.sep() or
               file==session or file:sub(1,#session+1)==session..path.sep(),"private path escapes original session")
        return file
    end
    local function operation(file,mode,payload,parent)
        local observed=parent and diagnostic("PrivateOperation",parent) or nil
        phase(observed,"preconditions","entered")
        file=own(file);payload=payload or ""
        assert(#payload<=4096 and (mode=="directory" or mode=="read" or mode=="write" or mode=="remove" or mode=="remove-directory"),"private operation outside bounds")
        assert(not cleaning or (mode=="read" and tracked[file] or mode=="remove" and tracked[file] or mode=="remove-directory" and (file==root or file==session)),
            "cleanup cannot acquire or publish private state")
        phase(observed,"preconditions","returned")
        phase(observed,"original-binding","entered")
        local selected=binding()
        phase(observed,"original-binding","returned")
        local operation_end=math.min(cleaning and cleanup_end or deadline,os.mclock()+10000,cleaning and cleanup_end or (request_deadline or deadline))
        local function operation_budget()
            budget();assert(os.mclock()<operation_end,"private operation exceeded original child deadline")
            return math.max(1,math.floor(operation_end-os.mclock()))
        end
        local ends,child,done = {},nil,false
        local function pair()
            local r,w=pipe.openpair("AA",8192)
            assert(r and w,"private pipe acquisition failed")
            table.insert(ends,r);table.insert(ends,w)
            return r,w
        end
        local ok,result=pcall(function()
            phase(observed,"pipe-acquisition","entered")
            local input,writer=pair();local reader,output=pair();local errors,error_writer=pair()
            phase(observed,"pipe-acquisition","returned")
            local vars={}
            for k,v in pairs(original_envs) do vars[k]=v end
            vars.WRECKSHOP_PRIVATE_PATH=file;vars.WRECKSHOP_PRIVATE_MODE=mode
            local envs={};for k,v in pairs(vars) do table.insert(envs,k.."="..v) end;table.sort(envs)
            phase(observed,"child-start","entered")
            child=assert(process.openv(selected.path,{"--single"},{curdir=ctx.root,envs=envs,stdin=input,stdout=output,stderr=error_writer}),"private child unavailable")
            phase(observed,"child-start","returned")
            phase(observed,"input-completion","entered")
            input:close();output:close();error_writer:close()
            if #payload>0 then assert(writer:write(payload,{block=true,timeout=operation_budget()})==#payload,"private input incomplete") end
            writer:close()
            phase(observed,"input-completion","returned")
            phase(observed,"terminal-and-output","entered")
            local raw="";local buffer=bytes(4097);local eof=false
            local function receive()
                operation_budget()
                local n,detail=reader:read(buffer,4097,{block=false})
                -- The second result is a bytes view on success, an error string on failure.
                assert(type(n)=="number" and not (n<0 and detail~=nil),"private output read failed")
                if n<0 then eof=true
                elseif n>0 then raw=raw..buffer:str(1,n);assert(#raw<=4096,"private output oversized") end
                return n
            end
            while true do
                operation_budget()
                if not eof then receive() end
                local ended,status=child:wait(0)
                if ended==1 then
                    -- A genuine terminal remains known even if status or drain
                    -- rejects the operation. Do not kill an already ended child.
                    done=true
                    phase(observed,"child-terminal","observed")
                    phase(observed,"output-drain","entered")
                    while not eof do if receive()==0 then budget();os.sleep(1) end end
                    phase(observed,"output-drain","returned")
                    phase(observed,"child-status","entered")
                    assert(status==0,"private child refused")
                    phase(observed,"child-status","returned")
                    return raw
                end
                assert(ended==0,"private child wait failed")
                budget();os.sleep(1)
            end
        end)
        if observed and not ok then observed.failureStage=observed.stage end
        phase(observed,"original-child-cleanup","entered")
        local cleanup=true
        if child then
            if not done then cleanup=pcall(function() child:kill();assert(child:wait(2000)==1,"private child cleanup terminal unresolved") end) end
            if done or cleanup then
                local released=pcall(function() child:close() end);cleanup=cleanup and released
                if not released then table.insert(uncertain,{child=child,endpoints=ends});ends={} end
            else
                -- Keep the original handle/endpoints. Unknown terminal is never cleanup success.
                table.insert(uncertain,{child=child,endpoints=ends});ends={}
            end
        end
        for _,endpoint in ipairs(ends) do
            if endpoint:cdata() then
                local released=pcall(function() endpoint:close() end);cleanup=cleanup and released
                if not released then table.insert(uncertain,{endpoints={endpoint}}) end
            end
        end
        phase(observed,"original-child-cleanup",cleanup and "returned" or "unavailable")
        if observed then
            observed.cleanupStatus=cleanup and "returned" or "unavailable"
            if not cleanup and not observed.failureStage then observed.failureStage="original-child-cleanup" end
        end
        assert(ok and cleanup,"private operation or cleanup failed; state preserved")
        phase(observed,"original-recheck","entered")
        binding()
        phase(observed,"original-recheck","returned")
        returned(observed)
        return result
    end
    local function remember(file,parent)
        local raw=operation(file,"read",nil,parent)
        local sha=digest(raw)
        assert(not tracked[file] or tracked[file]==sha,"changed private output preserved")
        tracked[file]=sha
        return raw
    end
    local function write(file,raw,parent)
        phase(parent,"request-creation","entered")
        assert(not os.exists(file) and not tracked[file],"private output already exists")
        operation(file,"write",raw,parent)
        phase(parent,"request-creation","returned")
        phase(parent,"request-verification","entered")
        assert(remember(file,parent)==raw,"private publication differs")
        phase(parent,"request-verification","returned")
    end
    local object={directory=session,working=work,label=label}
    -- Retain actual unresolved handles even if preparation cannot return a provider.
    assert(not ctx.daybreak_private_custody,"original private custody already allocated")
    ctx.daybreak_private_custody=object
    object.unresolved=uncertain
    function object.expect(role)
        assert(not cleaning,"cleanup cannot acquire a role");budget()
        assert(not expected_roles[role] and not originals[role],"original role request reused")
        expected_roles[role]=true
    end
    function object.prepare(endpoint)
        assert(not cleaning and object.endpoint==nil,"original preparation reused");budget()
        -- Native parser remains authoritative. Only the original explicit loopback intent enters it.
        assert(type(endpoint)=="string" and endpoint:match("^127%.0%.0%.1:%d+$"),"explicit loopback endpoint required")
        local port=tonumber(endpoint:match(":(%d+)$"));assert(port and port>=1 and port<=65535,"invalid local port")
        object.endpoint=endpoint
        operation(root,"directory")
        os.mkdir(path.join(work,".data/tmp"))
        local request=path.join(root,"provision.toml")
        write(request,'label = "'..label..'"\nendpoint = "'..endpoint..'"\nplayers = [1, 2]\n')
        local selected=binding()
        native.run(ctx,{argv={server,"--provision",request},cwd=work,envs=selected.envs,
            dir=path.join(ctx.work_dir,"provision"),timeout_ms=budget(),deadline=deadline,
            verify=function() binding() end,logs_only=true})
        for _,name in ipairs({"server.bin","client-0.token","client-1.token","tickets.list"}) do remember(path.join(session,name)) end
        write(path.join(session,"policy.toml"),"movement = true\nread_x = true\ncontact = true\n")
        qualification=os.getenv("WRECKSHOP_LOCAL_QUALIFICATION")
        assert(not qualification or qualification=="1","invalid local qualification opt-in")
        write(path.join(session,"issuer.toml"),"version = 1\nqualification = "..(qualification=="1" and "true" or "false").."\n")
        return object
    end
    function object.issue(player,attempt)
        local observed=diagnostic("Issue")
        if observed then
            local public=ctx.launch_record.daybreakIssueObservation
            if type(public)=="table" and public.schemaVersion==1 then observed.publicObservation=public end
        end
        phase(observed,"preconditions","entered")
        assert(not cleaning,"cleanup cannot issue a role");budget()
        assert(ordinal[player] and attempt==ordinal[player]+1 and attempt<=4 and issued<8,"private issuance order refused")
        local next=issued+1
        local file=path.join(session,"issued-"..next..".token")
        assert(not os.exists(file),"fresh ticket output already exists")
        local reference="issue-"..hash.uuid4():gsub("-",""):lower()
        phase(observed,"preconditions","returned")
        write(path.join(session,"issue-"..next..".request"),"player = "..(player=="A" and "1" or "2").."\nordinal = "..attempt..'\nevidence_id = "'..reference..'"\n',observed)
        local end_at=math.min(deadline,os.mclock()+10000)
        request_deadline=end_at
        local prefix=object.endpoint.."\n"
        phase(observed,"response-wait","entered")
        local ok,result=pcall(function()
            while true do
                budget()
                if os.isfile(file) then
                    phase(observed,"response-read","entered")
                    local read,raw=pcall(operation,file,"read",nil,observed)
                    if read then phase(observed,"response-read","returned") end
                    phase(observed,"response-verification","entered")
                    if read and #raw==#prefix+2048 and raw:sub(1,#prefix)==prefix then
                        assert(not tracked[file],"fresh native ticket reused")
                        tracked[file]=digest(raw)
                        phase(observed,"response-verification","returned")
                        return true
                    end
                end
                assert(os.mclock()<end_at,"fresh native ticket deadline exceeded")
                os.sleep(20)
            end
        end)
        request_deadline=nil
        phase(observed,"response-wait",ok and result==true and "returned" or "unavailable")
        if not ok or result~=true then phase(observed,"response-unavailable","observed") end
        assert(ok and result==true,"fresh native ticket not completed within original deadline")
        issued=next;ordinal[player]=attempt
        returned(observed)
        return file,reference
    end
    -- Qualification is an explicit original case, never selected by a receipt
    -- or inferred from the ordinary Full mode. One outstanding effect, no retry.
    local exercises={
        FullDisplay={"addon-disabled","movement-denied","grants-restored","expired-generation",
            "bad-second-command","bad-worker-reply","worker-interrupted","fresh-worker-control"},
        AddonDenial={"addon-disabled","movement-denied","position-hidden","contact-hidden","grants-restored",
            "expired-generation","bad-second-command","bad-worker-reply","worker-interrupted","fresh-worker-control"}}
    local scopes={
        ["addon-disabled"]="nativeHostOperation",["movement-denied"]="nativeHostOperation",
        ["position-hidden"]="nativeHostOperation",["contact-hidden"]="nativeHostOperation",["grants-restored"]="nativeHostOperation",
        ["expired-generation"]="armedHostValidatorFixture",["bad-second-command"]="armedHostValidatorFixture",
        ["bad-worker-reply"]="armedHostValidatorFixture",["worker-interrupted"]="armedOwnedWorkerLoss",
        ["fresh-worker-control"]="recoveryReady"}
    local evidence_root
    local function positive(value)
        local decimal=identity.decimal(value)
        assert(decimal~="0","nonpositive original control identity")
        return decimal
    end
    function object.control(name,before,host,exercise)
        local observed=diagnostic("Control")
        if observed then
            observed.nativeApplication="unavailable"
            local public=ctx.launch_record.daybreakControlObservation
            if type(public)=="table" and public.schemaVersion==1 then observed.publicObservation=public end
        end
        phase(observed,"preconditions","entered")
        assert(not cleaning and not control_failed and qualification=="1" and
            os.getenv("WRECKSHOP_LOCAL_QUALIFICATION")=="1","qualification unavailable or original control already failed")
        budget()
        local ids=exercises[exercise]
        local index=controls+1
        assert(ids and original_exercise==exercise and original.exercise==original_exercise and index<=#ids and ids[index]==name and
            (not control_exercise or control_exercise==exercise) and type(before)=="number" and
            before>0 and before%1==0 and before<=9007199254740991,"frozen original control order or cutoff refused")
        local retained=originals.Host
        assert(retained and retained.record==host and host.role=="Host" and host.pid==retained.pid and
            host.run==retained.run and host.session==retained.session and host.identity==retained.identity and
            host.directory==retained.directory and host.native_capture==retained.capture,"original Host control association changed")
        local running=core.read(path.join(retained.directory,"running.json"))
        assert(running.schema==1 and running.pid==retained.pid and running.capture==retained.capture,
            "original Host control acquisition changed")
        local pid,run,session_id,capture=positive(retained.pid),positive(retained.run),positive(retained.session),positive(retained.identity)
        local request=path.join(session,"control-"..index..".request")
        local reply=path.join(session,"control-"..index..".reply")
        assert(not os.exists(reply) and not tracked[reply] and not pending_replies[reply],"original control reply reused")
        phase(observed,"preconditions","returned")
        control_exercise=exercise;control_failed=true
        -- Retain the expected output before publication. Unknown, late or
        -- replaced bytes are not adopted during cleanup merely because named.
        pending_replies[reply]=true
        write(request,'control = "'..name..'"\nbefore_tick = '..identity.decimal(before)..'\n',observed)
        request_deadline=math.min(deadline,os.mclock()+10000)
        phase(observed,"response-wait","entered")
        local ok,raw=pcall(function()
            while true do
                budget()
                if os.exists(reply) then
                    phase(observed,"response-read","entered")
                    local raw=operation(reply,"read",nil,observed)
                    phase(observed,"response-read","returned")
                    return raw
                end
                os.sleep(20)
            end
        end)
        request_deadline=nil
        phase(observed,"response-wait",ok and "returned" or "unavailable")
        if not ok then phase(observed,"response-unavailable","observed") end
        assert(ok,"original native control reply unavailable within deadline; state preserved")
        phase(observed,"response-verification","entered")
        local proof=lossless.decode(raw,"original native control receipt")
        local fields={Control=true,Tick=true,EvidenceId=true,Status=true,EffectiveMask=true,WorkerIncarnation=true,
            ServerPid=true,RunId=true,SessionId=true,ProcessIdentity=true,Reason=true,Scope=true}
        assert(lossless.is_object(proof),"native control receipt is not an object")
        local count=0
        for key in pairs(proof) do assert(fields[key],"unexpected native control receipt field");count=count+1 end
        assert(count==12,"native control receipt fields incomplete")
        local tick=identity.decimal(proof.Tick)
        assert(proof.Control==name and type(proof.ServerPid)=="number" and proof.ServerPid<=4294967295 and
            positive(proof.ServerPid)==pid and positive(proof.RunId)==run and positive(proof.SessionId)==session_id and
            positive(proof.ProcessIdentity)==capture and proof.EvidenceId=="host-control-"..pid.."-"..index.."-"..tick and
            type(proof.EffectiveMask)=="number" and proof.EffectiveMask%1==0 and proof.EffectiveMask>=0 and proof.EffectiveMask<=7 and
            proof.Scope==scopes[name] and (proof.Status=="applied" or proof.Status=="unavailable"),
            "native control receipt differs from original Host, control or scope")
        if proof.WorkerIncarnation~=json.purenull then positive(proof.WorkerIncarnation) end
        assert(proof.Reason==json.purenull or type(proof.Reason)=="string","native control receipt reason is not typed")
        assert(proof.Status~="applied" or proof.Reason==json.purenull,"native applied receipt has a refusal reason")
        assert(not tracked[reply],"original native control reply already retained")
        tracked[reply]=digest(raw)
        phase(observed,"response-verification","returned")
        phase(observed,"receipt-retention","entered")
        -- Publish only this verified first-party receipt, verbatim. The native
        -- identity remains native; the retained public occurrence is separate.
        budget()
        if not evidence_root then
            evidence_root=ordinary(path.join(original_work,"connection-evidence"))
            assert(not os.exists(evidence_root),"preserving original control evidence")
            os.mkdir(evidence_root)
        end
        local public=ordinary(path.join(evidence_root,"control-"..index..".json"))
        assert(not os.exists(public),"preserving original public control receipt")
        io.writefile(public,raw,{encoding="binary"})
        assert(io.readfile(public,{encoding="binary"})==raw,"retained native control receipt differs")
        local sha=digest(raw)
        assert(hash.sha256(public):upper()==sha,"retained native control receipt digest differs")
        proof.originalRaw=raw;proof.originalRef=public..":1";proof.sha256=sha;proof.sourcePath=public;proof.beforeTick=before
        phase(observed,"receipt-retention","returned")
        -- Native application becomes known only from this verified, publicly
        -- retained receipt. A late applied receipt is still a failed control.
        if observed then
            observed.receipt={tick=proof.Tick,originalRef=proof.originalRef,sha256=sha,status=proof.Status}
            observed.nativeApplication=proof.Status
        end
        phase(observed,"original-cutoff","entered")
        -- A genuine unavailable or late receipt remains public failure evidence.
        local cutoff=identity.decimal(before)
        assert(#tick<#cutoff or (#tick==#cutoff and tick<cutoff),"native control receipt missed original cutoff; evidence retained")
        assert(proof.Status=="applied","original native control unavailable; evidence retained")
        phase(observed,"original-cutoff","returned")
        controls=index;control_failed=false
        returned(observed)
        return proof
    end
    function object.verify(file) assert(tracked[file] and digest(operation(file,"read"))==tracked[file],"private custody changed");return true end
    function object.write(file,raw) write(file,raw) end
    function object.read(file) return remember(file) end
    function object.register(record)
        assert(not cleaning,"cleanup cannot admit a role")
        assert(expected_roles[record.role] and not originals[record.role] and record.directory==path.join(ctx.work_dir,record.role),"original native role reused")
        local row=core.read(path.join(record.directory,"running.json"))
        assert(row.schema==1 and row.pid==record.pid and type(row.capture)=="string" and #row.capture==32,"original native acquisition missing")
        originals[record.role]={record=record,capture=row.capture,pid=row.pid,directory=record.directory,
            run=record.run,session=record.session,identity=record.identity}
        -- This original child already exists. Retain its actual acquisition
        -- before admission can refuse on cancellation/deadline; refusal grants
        -- no new operation and cannot erase an original cleanup obligation.
        budget()
        return true
    end
    function object.closed_roles(only)
        local rows={}
        for role,original_role in pairs(originals) do
          if not only or only==role then
            local dir=original_role.directory
            assert(not os.islink(dir),"original native role directory redirected")
            local running=core.read(path.join(dir,"running.json"))
            local row=core.read(path.join(dir,"terminal.json"))
            assert(running.capture==original_role.capture and running.pid==original_role.pid and row.schema==1 and
                row.pid==original_role.pid and row.cleanup_failed==false and row.held==false and
                core.is_array(row.remaining) and #row.remaining==0,"original native terminal/cleanup missing")
            local observed=row.capture_status
            assert(observed and observed.capture==original_role.capture and observed.pid==original_role.pid and
                observed.schema==1 and observed.final==true and core.is_array(observed.streams) and #observed.streams==2,
                "original native stream closure missing")
            for i,name in ipairs({"stdout","stderr"}) do
                local stream=observed.streams[i];local log=path.join(dir,name..".log")
                assert(stream.name==name and stream.state=="closed" and type(stream.bytes)=="number" and
                    stream.bytes>=0 and stream.bytes%1==0 and not os.islink(log) and os.isfile(log) and
                    os.filesize(log)==stream.bytes,"original native stream extent differs after closure")
            end
            rows[role]=row
          end
        end
        return rows
    end
    function object.release()
        assert(not closed,"original cleanup already completed")
        if not cleanup_end then cleanup_end=os.mclock()+30000 end
        assert(os.mclock()<cleanup_end,"original cleanup allowance expired; state preserved")
        assert(table.empty(uncertain),"original private child terminal unresolved; state preserved")
        for role in pairs(expected_roles) do
            assert(originals[role],"original requested role has no retained acquisition/closure; state preserved")
        end
        local rows=object.closed_roles()
        if originals.Host then assert(rows.Host.accounting_complete==true,"original Host worker accounting incomplete") end
        -- The original cleanup allowance is separate from the expired operation
        -- or session. It starts once, cannot be renewed, and only removes exact
        -- retained bytes after every original writer has genuinely closed.
        cleaning=true
        budget()
        if capability then binding() end
        for _,dir in ipairs({root,session}) do
            assert(not os.exists(dir) or os.isdir(dir),"private directory replaced by non-directory; preserved")
            if os.isdir(dir) then
                assert(not os.islink(dir),"private cleanup directory redirected")
                assert(#os.dirs(path.join(dir,"*"))==0,"unknown private directory preserved")
                for _,file in ipairs(os.files(path.join(dir,"*"))) do assert(tracked[file],"unknown private content preserved") end
            end
        end
        -- Native normal shutdown can remove its own original credentials first.
        -- Only still-present, independently retained exact bytes may be unlinked here.
        for file,sha in pairs(tracked) do
            if os.exists(file) then assert(digest(operation(file,"read"))==sha,"changed private output preserved") end
        end
        for file,sha in pairs(tracked) do
            if os.exists(file) then
                assert(digest(operation(file,"read"))==sha,"replaced private output preserved")
                operation(file,"remove")
            end
        end
        for _,dir in ipairs({session,root}) do if os.isdir(dir) then operation(dir,"remove-directory") end end
        closed=true;ctx.daybreak_private_custody=nil
        return true
    end
    return object
end