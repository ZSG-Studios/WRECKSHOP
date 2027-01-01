-- Actual-production Protocol preparation and refusal-loop regression; inert dependencies only.
-- Inert handles and receipts stay inside this case's work directory.
function check(ctx, work)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local opt={rootdir=ctx.root,anonymous=true}
    local protocol=import("tools.pipeline.domains.daybreak.protocol",opt)
    local live=import("tools.pipeline.domains.launch.live_roles",opt)
    local status=import("tools.pipeline.domains.launch.status",opt)
    local launch=import("tools.pipeline.core.launch",opt)
    local session=import("tools.pipeline.domains.launch.session",opt)
    local data=import("tools.pipeline.core.data",opt)
    local json=import("core.base.json",{anonymous=true})
    local bytes=import("core.base.bytes",{anonymous=true})
    assert(type(work)=="string" and os.isdir(work) and not os.islink(work),"Missing isolated Protocol fixture work root")
    assert(type(debug)=="table" and type(debug.getmetatable)=="function" and type(debug.setmetatable)=="function",
        "Missing actual Xmake debug collaborator for protected Protocol reporting")
    local source=assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/daybreak/launch.lua"),{encoding="binary"}))
    local function unique(needle,start)
        local at=assert(source:find(needle,start or 1,true),"Missing original Protocol boundary: "..needle)
        assert(not source:find(needle,at+#needle,true),"Ambiguous original Protocol boundary: "..needle)
        return at
    end
    local function compile(block,names,tail)
        local bindings={}
        for _,name in ipairs(names) do bindings[#bindings+1]="local "..name.."=env."..name end
        return assert(("function(env)\n"..table.concat(bindings,"\n").."\n"..block.."\n"..tail.."\nend"):deserialize(),"Original Protocol block did not compile")
    end
    local guard_first=unique("    local deadline_capture=input.deadlineCapture")
    local guard_call="    deadline_environment_guard(os.getenvs());deadline_environment_guard(e.envs)"
    local guard_at=source:find(guard_call.."\r\n",guard_first,true) or source:find(guard_call.."\n",guard_first,true)
    local guard_after=assert(guard_at,"Missing original Protocol startup environment checks")+#guard_call
    local first=unique("    local protocol_incompatible,protocol_incompatible_binding")
    local after=unique("    -- No token is issued or older than this.",first)
    local provision=unique("    local provisioned_ms=os.mclock()",after)
    local connection=unique('    local connection=import("tools.pipeline.domains.daybreak.connection",opt).open',provision)
    assert(guard_first<guard_after and guard_after<first and
        first<after and after<provision and provision<connection,"Readiness guard order changed before provisioning")
    local ready=compile(source:sub(guard_first,guard_after-1).."\n"..source:sub(first,after-1),
        {"assert","type","pairs","pcall","math","os","path","ctx","input","pins","build","e","images",
         "role_image_hash","ordinary","native","deadline","raise","hostless"},
        "return protocol_incompatible,protocol_incompatible_binding")
    local provider_start=unique("    local provider={images=images,scope=",connection)
    local bind_first=assert(source:find('    if input.mode=="Protocol" then',provider_start,true),"Missing original incompatible rebind")
    local bind_after=unique("    provider.paired_readiness=paired",bind_first)
    local rebind=compile(source:sub(bind_first,bind_after-1),{"assert","input","provider","protocol_incompatible","protocol_incompatible_binding","os","role_image_hash","build","ctx","e","pins","ordinary","path"},"return provider")
    local function refused(expected,action)
        local ok,reason=pcall(action)
        assert(not ok and tostring(reason):find(expected,1,true),"Missing Protocol refusal: "..expected.."; got "..tostring(reason))
    end
    local function preparation(mode,options)
        options=options or {}
        local f={calls={},now=1000,native=0,binds=0}
        local function event(name) f.calls[#f.calls+1]=name end
        local helper=string.rep("A",64)
        local incompatible="/inert/roles/client/wreckshop-client-incompatible.exe"
        local env={assert=assert,type=type,pairs=pairs,pcall=pcall,math=math,deadline=100000,hostless=mode=="PendingConnection",
            raise=raise,input={mode=mode,incompatible=string.rep("B",64)},pins={PrivateHelperSha256=helper,RoleBuildSha256={client="client-receipt",server="server-receipt"},ArtifactSha256={worker="worker-digest"}},
            ctx={work_dir="inert-work",launch_record={},cancelled=function() return options.cancelled==true end},
            e={role_root="/inert/roles",suffix=".exe"},images={client="client-image",server="server-image",worker="worker-image"},
            path={join=function(...) return table.concat({...},"/") end},
            os={mclock=function() return f.now end,isfile=function(file) return file==incompatible and not options.missing end},
            ordinary=function(file) assert(file==incompatible);return file end}
        if options.selected then env.input.deadlineCapture={} end
        env.os.getenvs=function() return options.inherited_env or {} end
        env.e.envs=options.base_env or {}
        env.role_image_hash=function(file)
            if file=="worker-image" then return "worker-digest" end
            assert(file==incompatible);return options.wrong_image and "wrong" or env.input.incompatible
        end
        env.build={private_role=function(_,_,file,pin)
            assert(pin==helper);f.binds=f.binds+1
            local name=file==incompatible and "incompatible" or file=="client-image" and "client" or "server"
            assert(file==incompatible or file=="client-image" or file=="server-image")
            event("bind-"..name)
            if name=="incompatible" and options.binding_error then raise("inert receipt/source/helper mismatch") end
            local envs={inertBound=name}
            for key,value in pairs(options.package_env or {}) do envs[key]=value end
            return {receiptSha256=name.."-receipt",sha256=helper,envs=envs}
        end}
        env.native={run=function(_,request)
            local name=request.argv[1]==incompatible and "incompatible" or request.argv[1]=="client-image" and "client" or "worker"
            local role=name=="worker" and "server" or name
            assert(request.envs.inertBound==role and request.cwd=="inert-work" and request.allow_failure==true)
            assert(request.dir=="inert-work/"..name.."-start" and request.timeout_ms==60000 and request.deadline==env.deadline)
            assert(#request.argv==2 and request.argv[2]==(name=="worker" and "--start-check" or "--join"),"Unexpected participating readiness arguments")
            event("start-"..name);f.native=f.native+1
            if name=="incompatible" then
                if options.native_error then raise("inert native start failure") end
                if options.expired then f.now=env.deadline end
            end
            return {code=name=="incompatible" and options.wrong_exit and 0 or 1,
                stderr=name=="incompatible" and options.missing_usage and "inert unexpected output" or name=="worker" and "usage: wreckshop-worker" or "usage: wreckshop --join"}
        end}
        f.env=env
        function f.run() f.image,f.binding=ready(env);return f.image end
        function f.rebind(options2)
            options2=options2 or {}
            local prior=env.build.private_role
            if options2.changed_receipt or options2.changed_helper then
                env.build.private_role=function(...)
                    local row=prior(...)
                    if options2.changed_receipt then row.receiptSha256="changed-receipt" end
                    if options2.changed_helper then row.sha256="changed-helper" end
                    return row
                end
            end
            env.provider={};env.protocol_incompatible=f.image;env.protocol_incompatible_binding=f.binding
            return rebind(env)
        end
        return f
    end
    local good=preparation("Protocol")
    assert(good.run()=="/inert/roles/client/wreckshop-client-incompatible.exe")
    assert(table.concat(good.calls,",")=="bind-client,start-client,bind-server,start-worker,bind-incompatible,start-incompatible","Original readiness binding/order differs")
    local selected=preparation("Protocol",{selected=true})
    assert(selected.run()==good.image and table.concat(selected.calls,",")==table.concat(good.calls,","),
        "Selected readiness changed the ordinary bound start sequence")
    assert(good.rebind().incompatible==good.image and good.binds==4)
    assert(selected.rebind().incompatible==selected.image and selected.binds==4)
    local ordinary_env=preparation("Protocol",{base_env={WRECKSHOP_PHASE_TIMING="inert"}})
    assert(ordinary_env.run()==good.image and ordinary_env.native==3,"Ordinary readiness refused its inert base environment")
    local marker_reason="deadline selection must originate in the original Host request"
    local conflict_reason="deadline selection conflicts with an inherited, base or package setup"
    for _,case in ipairs({
        {options={inherited_env={wreckshop_protocol_deadline_selection="inert"}},reason=marker_reason,binds=0},
        {options={selected=true,inherited_env={wReCkShOp_PhAsE_tImInG="inert"}},reason=conflict_reason,binds=0},
        {options={selected=true,base_env={wreckshop_inert_selection="inert"}},reason=conflict_reason,binds=0},
        {options={selected=true,package_env={wreckshop_frame_control="inert"}},reason=conflict_reason,binds=1},
    }) do
        local f=preparation("Protocol",case.options)
        refused(case.reason,f.run)
        assert(f.native==0 and f.binds==case.binds,"Environment refusal crossed its readiness boundary")
    end
    for _,mode in ipairs({"EarlyMovement","Full","Steady","RejoinVariant","PendingConnection"}) do
        local f=preparation(mode);assert(f.run()==nil)
        assert(f.native==(mode=="PendingConnection" and 1 or 2) and f.binds==(mode=="PendingConnection" and 1 or 2),"Protocol readiness escaped its mode")
    end
    for _,option in ipairs({"missing","wrong_image","binding_error"}) do
        local o={};o[option]=true;local f=preparation("Protocol",o)
        refused(option=="binding_error" and "inert receipt/source/helper mismatch" or "original incompatible image pin differs",f.run)
        assert(f.native==2,"Invalid incompatible binding launched a readiness child")
    end
    for _,option in ipairs({"wrong_exit","missing_usage","native_error"}) do
        local o={};o[option]=true;local f=preparation("Protocol",o)
        refused("incompatible image not ready",f.run);assert(f.native==3)
    end
    local cancelled=preparation("Protocol",{cancelled=true})
    refused("original session cancelled or deadline elapsed",cancelled.run)
    local expired=preparation("Protocol",{expired=true})
    refused("original session cancelled or deadline elapsed",expired.run)
    for _,option in ipairs({"changed_receipt","changed_helper"}) do
        local f=preparation("Protocol");f.run();local o={};o[option]=true
        refused("original incompatible readiness package changed",function() f.rebind(o) end)
    end
    local not_prepared=preparation("Protocol")
    refused("original incompatible readiness missing",function() not_prepared.rebind() end)

    local pin_first=unique("local function pin(v)")
    local pin_after=unique("local function ordinary(file)",pin_first)
    local actor_first=unique("    local function observed_actor(role)")
    local reporter_first=unique("    local function protocol_failure(",actor_first)
    local reporter_after=unique("    local function cutoff_observed(",reporter_first)
    local bind_reporter=compile(source:sub(pin_first,pin_after-1)..source:sub(actor_first,reporter_after-1),
        {"assert","type","math","path","pcall","json","debug","ctx","input","label","run","deadline","special","records","original_attempts","captures",
         "provider","phases","obs","os"},"return protocol_failure")
    local continuity_first=unique("        local signal=provider.plan and (provider.plan.Signals[name] or provider.runtime_signals[name])")
    local continuity_after=unique('        if name=="blank-menu-camera" and not signal then',continuity_first)
    local continuity=compile(source:sub(continuity_first,continuity_after-1),
        {"assert","math","os","scan","provider","records","phases","protocol_failure","name","role","attempt","pid","capture","limit"},"return signal")
    local branch_first=unique('        elseif signal.Kind=="ProtocolRefusal" then')
    local branch_after=assert(source:find('        elseif signal.Kind=="ReplacementFrame" or signal.Kind=="NativeBeforeExpiry" then',branch_first,true))
    local branch=source:sub(branch_first,branch_after-1)
    local loop_first=assert(branch:find("            while not sample do",1,true))
    local loop_after=assert(branch:find("            phases[name]=sample",loop_first,true))
    assert(not branch:find("            while not sample do",loop_first+1,true) and not branch:find("            phases[name]=sample",loop_after+1,true),"Ambiguous actual refusal loop")
    local loop=compile("local sample\n"..branch:sub(loop_first,loop_after-1),
        {"assert","budget","provider","scan","records","signal","protocol","obs","candidate","phases","pins","input","os","until_time",
         "protocol_failure","name","role","attempt","pid","capture","limit"},"return sample")
    local function digest(raw) return hash.sha256(bytes.new(raw)):upper() end
    local issued="issue-"..string.rep("a",32)
    local ids={Host=101,A=102,Incompatible=103}
    local identity={Host=1001,A=1002,Incompatible=1003}
    local function refusal_fixture(options)
        options=options or {}
        local f={now=1000,scans=0,sleeps=0,checks=0,budgets=0,clock_reads={},projections=0}
        local folder=options.folder or work
        local authority=path.join(folder,"Host.authority.jsonl")
        local row={kind="protocolRefused",sequence=3,evidenceId=issued,reason="protocol-mismatch",
            expectedProjectSha256=string.rep("C",64),observedProjectSha256=string.rep("D",64),tick=799,
            originalRaw="inert retained refusal row",originalRef=authority..":4"}
        if options.row then for key,value in pairs(options.row) do row[key]=value end end
        local records,original_attempts={},{}
        for role,pid in pairs(ids) do
            local capture=string.format("%032x",pid)
            records[role]={attempt=1,pid=pid,identity=identity[role],native_capture=capture}
            original_attempts[role]={source={role=role,attempt=1,pid=pid,capture=capture,directory=role}}
        end
        local host_tick=options.host_tick or 800
        records.Host.latest_tick,records.Host.authority=host_tick,authority
        records.Incompatible.issuedEvidenceId=issued
        local signal={Kind="ProtocolRefusal",SourceRole="Incompatible",ByTick=800}
        local record={phase="verify-role-barrier",processes=data.array()}
        local current={root=ctx.root,host="linux",work_dir=folder,launch_record=record,cancelled=function() return false end}
        local env={assert=assert,type=type,math=math,path=path,pcall=pcall,json=json,debug=debug,ctx=current,label="protocol-fixture",run=9,
            protocol=protocol,records=records,original_attempts=original_attempts,captures=identity,signal=signal,
            obs={journal={},commits={},admissions={}},candidate=records.Incompatible,phases={["a-exit"]={tick=200}},
            pins={ProtocolSha256=string.rep("C",64)},input={mode="Protocol",diagnosticProjectSha256=string.rep("D",64)},
            until_time=options.until_time or 2000,deadline=options.deadline or 10000}
        env.name,env.role,env.attempt,env.pid,env.capture,env.limit="protocol-refusal","Incompatible",1,ids.Incompatible,records.Incompatible.native_capture,env.deadline
        local host_row={kind="laneCommit",tick=host_tick,sequence=5,originalRef=authority..":6",originalRaw="inert cached Host commit"}
        if options.crossed_sample then host_row.originalRef=path.join(folder,"crossed.jsonl")..":6" end
        if not options.unavailable_sample then env.obs.journal[5]=host_row;env.obs.commits[host_tick]=host_row end
        env.obs.digest=function(raw)
            f.projections=f.projections+1
            if options.projection_throw then raise("WS309 private projection detail") end
            if options.on_projection then options.on_projection(current) end
            f.now=f.now+(options.projection_delay or 0)
            if options.invalid_digest then return "invalid private digest" end
            return digest(raw)
        end
        if options.equal_projects then env.input.diagnosticProjectSha256=env.pins.ProtocolSha256;row.observedProjectSha256=env.pins.ProtocolSha256 end
        if options.no_evidence then env.candidate.issuedEvidenceId=nil end
        if not options.missing and not options.arrive then env.obs.journal[row.sequence]=row end
        if options.duplicate then env.obs.journal[4]=row end
        env.budget=function()
            f.budgets=f.budgets+1
            assert(not options.cancelled and f.now<10000,"inert cancellation/global deadline")
        end
        env.provider={plan={Signals={ ["protocol-refusal"]=signal,["b-first-join"]={ByTick=800} }},runtime_signals={},ops={check=function()
            f.checks=f.checks+1;if options.owner_error then raise("inert owner check failed") end
        end}}
        env.scan=function()
            f.scans=f.scans+1
            if options.scan_error then raise("inert scan failed") end
            if options.arrive and f.scans==options.arrive then env.obs.journal[row.sequence]=row end
        end
        env.os={mclock=function()
            local now=f.now
            f.clock_reads[#f.clock_reads+1]=now
            f.now=now+(options.clock_step or 0)
            return now
        end,sleep=function(ms)
            assert(ms==50);f.sleeps=f.sleeps+1;f.now=f.now+ms
        end}
        env.protocol_failure=bind_reporter(env)
        f.row=row;f.env=env;f.host_row=host_row
        function f.run() return loop(env) end
        function f.continuity()
            env.phases["protocol-refusal"]=row
            env.name,env.role,env.pid,env.capture="protocol-host-after","Host",ids.Host,records.Host.native_capture
            return continuity(env)
        end
        return f
    end
    for _,tick in ipairs({799,800,801,5455}) do
        local f=refusal_fixture({host_tick=tick})
        assert(f.run()==f.row and f.scans==1 and f.sleeps==0,"Original timely fact read late was lost")
        assert(f.env.ctx.launch_record.providerFailure==nil and f.env.ctx.launch_record.failureCode==nil)
    end
    for _,tick in ipairs({800,801,5455}) do
        local f=refusal_fixture({missing=true,host_tick=tick})
        refused("protocol refusal missed original B cutoff",f.run)
        assert(f.sleeps==0 and f.scans==1)
    end
    local arrives=refusal_fixture({host_tick=799,arrive=2})
    assert(arrives.run()==arrives.row and arrives.sleeps==1 and arrives.scans==2)
    assert(arrives.env.ctx.launch_record.providerFailure==nil and arrives.env.ctx.launch_record.failureCode==nil)
    local wall=refusal_fixture({host_tick=799,missing=true,until_time=1050})
    refused("original protocol refusal wait expired",wall.run)
    assert(wall.sleeps==1 and wall.scans==2)
    local late_wall=refusal_fixture({until_time=1000})
    refused("original protocol refusal wait expired",late_wall.run)
    for _,o in ipairs({{cancelled=true},{owner_error=true},{scan_error=true}}) do
        local f=refusal_fixture(o)
        refused(o.cancelled and "inert cancellation/global deadline" or o.owner_error and "inert owner check failed" or "inert scan failed",f.run)
        assert(f.sleeps==0)
    end
    local deadline=refusal_fixture();deadline.now=10000
    refused("inert cancellation/global deadline",deadline.run)
    for _,row in ipairs({{tick=200},{tick=199},{tick=800},{tick=801},{evidenceId="crossed"},
        {reason="other"},{expectedProjectSha256=string.rep("E",64)},{observedProjectSha256=string.rep("E",64)}}) do
        local f=refusal_fixture({row=row})
        refused("native protocol refusal does not match original candidate/window/schema",f.run)
        assert(f.sleeps==0)
    end
    for _,o in ipairs({{equal_projects=true},{no_evidence=true}}) do
        local f=refusal_fixture(o)
        refused("native protocol refusal does not match original candidate/window/schema",f.run)
    end
    local duplicate=refusal_fixture({duplicate=true})
    refused("ambiguous original protocol occurrence",duplicate.run)

    local cutoff_text="protocol refusal missed original B cutoff"
    local wait_text="original protocol refusal wait expired"
    local continuity_text="protocol refusal left no original A continuity window"
    local cutoff_code="protocol-refusal-missed-original-b-cutoff"
    local wait_code="original-protocol-refusal-wait-expired"
    local continuity_code="protocol-refusal-left-no-original-a-continuity-window"
    local first_reason="Session failed during verify-role-barrier"

    local function exact(actual,expected)
        if actual==expected then return true end
        if type(actual)~="table" or type(expected)~="table" or actual==json.purenull or expected==json.purenull then return false end
        for key,value in pairs(expected) do if not exact(actual[key],value) then return false end end
        for key in pairs(actual) do if expected[key]==nil then return false end end
        return true
    end
    local function actor(role)
        return {role=role,attempt=1,pid=ids[role],capture=string.format("%032x",ids[role]),identity=identity[role]}
    end
    local function retained(row)
        if not row then return json.purenull end
        local line=row.sequence+1
        return {tick=row.tick,sequence=row.sequence,line=line,source="Host.authority.jsonl",
            ref="Host.authority.jsonl:"..line,retainedRawSha256=digest(row.originalRaw),status="original-retained; sample-time-unavailable"}
    end
    local function expected_report(f,case)
        local env=f.env
        local selected=case.selected and f.row or nil
        local host_sample=not case.unavailable_sample and f.host_row or nil
        local waiting=case.predicate=="protocol-wait-expired"
        local joining=case.continuity==true
        return {schemaVersion=1,phase="verify-role-barrier",barrier=joining and "protocol-host-after" or "protocol-refusal",
            mode="Protocol",predicate=case.predicate,runId="protocol-fixture",run=9,session=9,
            actor=actor(joining and "Host" or "Incompatible"),host=actor("Host"),candidate=actor("Incompatible"),
            ownerState={latestKnownHostTick=env.records.Host.latest_tick,stopPresent=false,stopVerdict=json.purenull,
                admissionPresent=false,selectedEventPresent=selected~=nil,issuedEvidenceId=issued},
            limits={tick=800,comparison="lt",observedComparisonTick=case.decision_tick or json.purenull,
                wallDeadlineMs=joining and json.purenull or env.until_time,sessionDeadlineMs=env.deadline,
                continuityLeadTicks=joining and 6 or json.purenull},
            clock={source="xmake-os.mclock-ms",failureObservedMs=case.observed_ms,
                sampleKind=waiting and "wait-comparison" or "failed-decision-reporter-entry"},
            hostSample=retained(host_sample),selectedSample=retained(selected),
            hostSampleStatus=host_sample and "last-retained; sample-time-unavailable" or "unavailable",
            selectedSampleStatus=selected and "original-retained; sample-time-unavailable" or "unavailable"}
    end

    local below=refusal_fixture({host_tick=793,row={tick=793}})
    assert(below.continuity().Tick==799 and below.env.provider.runtime_signals["protocol-a-after"].Tick==799 and
        below.env.ctx.launch_record.providerFailure==nil,"In-window continuity emitted a failure or changed the actual target")

    -- Run the real supervisor through the failing barrier. Only its native
    -- handles are substituted. Successful prefix barriers retain exact actors.
    local function received(case)
        local folder=path.join(work,case.id)
        assert(not os.exists(folder) and not os.islink(folder),"Expected fresh provider receipt directory")
        os.mkdir(folder)
        case.folder,case.deadline=folder,os.mclock()+30000
        local f=refusal_fixture(case)
        local env,current=f.env,f.env.ctx
        local record=current.launch_record
        local provider,started,closed,teardown=env.provider,{},{},{}
        local report_at_release,code_at_release,clock_reads
        local function note(value) teardown[#teardown+1]=value end
        local process={}
        function process.start(_,request)
            local role=path.filename(request.dir)
            assert(ids[role] and not started[role],"Unexpected Protocol successor or repeated start")
            local marker=actor(role)
            local attempt={capture=marker.capture,terminal_sha256=string.rep("A",64)}
            started[role]=attempt
            record.processes[#record.processes+1]=attempt
            os.mkdir(request.dir)
            data.write(path.join(request.dir,"running.json"),{schema=1,pid=marker.pid,capture=marker.capture})
            return {attempt=attempt,poll=function() return closed[role]==true end,
                child_exit=function() if closed[role] then return {pid=marker.pid,code=0} end end,
                log_status=function()
                    local running={IsFaulted=false,IsCanceled=false,IsCompleted=false}
                    return {running,running}
                end,
                observe_client=function() return true end,
                cancel=function() note("cancel-"..role) end,
                finish=function(disposal)
                    if disposal then note("finish-"..role) else assert(closed[role]) end
                    return {pid=marker.pid,code=0,cleanup_failed=false}
                end}
        end
        provider.images={server="inert-server",client="inert-client"}
        provider.incompatible="inert-incompatible"
        function provider.request(role,attempt)
            assert(ids[role] and attempt==1,"B:2 requested after a failed barrier")
            return {}
        end
        function provider.started(role,attempt,pid,dir)
            assert(started[role] and attempt==1 and pid==ids[role] and dir==path.join(folder,role))
            return true
        end
        function provider.request_stop(role,mode,limit)
            assert(role=="Incompatible" and mode=="Clean" and limit==env.deadline)
            closed[role]=true
            return true
        end
        function provider.diagnostics(role)
            assert(role=="Incompatible")
            return {"client_leave phase=local_exit scope=no_session epoch=none"},{}
        end
        function provider.stopped(role,pid,_,stop)
            assert(role=="Incompatible" and pid==ids[role] and stop.verdict=="protocol-local-exit")
            env.records[role].stop=stop
            return true
        end
        function provider.confirm_barrier(name,role,attempt,pid,capture,limit)
            local expected=actor(role)
            assert(attempt==expected.attempt and pid==expected.pid and capture==expected.capture and limit==env.deadline,
                "Actual supervisor supplied inconsistent Protocol context")
            if name=="protocol-refusal" or name=="protocol-host-after" then
                env.name,env.role,env.attempt,env.pid,env.capture,env.limit=name,role,attempt,pid,capture,limit
                if name=="protocol-refusal" then
                    local selected=f.run()
                    env.phases[name]=selected
                    assert(case.continuity and selected==f.row,"Failed refusal reached successor operation")
                    f.clock_reads={}
                else
                    continuity(env)
                    raise("Failed continuity reached successor operation")
                end
            end
            return {name=name,role=role,attempt=attempt,pid=pid,capture=capture,sha256=string.rep("A",64)}
        end
        function provider.execute(ops)
            ops.start("Host",1);ops.barrier("Host","host-ready")
            ops.start("A",1);ops.barrier("A","a-exit")
            ops.start("Incompatible",1)
            record.failureCode=case.earlier_code
            current.launch_failure=case.earlier_cause
            ops.barrier("Incompatible","protocol-refusal")
            ops.stop("Incompatible","CleanIfRunning")
            ops.barrier("Host","protocol-host-after")
            ops.barrier("A","protocol-a-after")
            ops.start("B",2)
            return true
        end
        function provider.drain_workers() note("drain");return true end
        function provider.release()
            note("release")
            report_at_release,code_at_release,clock_reads=record.providerFailure,record.failureCode,#f.clock_reads
            f.now=f.now+1000
            if case.dirty then
                current.daybreak_release_result={complete=false,failures={"original private connection cleanup unresolved"}}
                raise("WS309 private cleanup exception")
            end
            return true
        end
        local ok,why=pcall(live.supervise,current,process,
            {mode="Protocol",incompatible="inert-incompatible-pin",pins={ArtifactSha256={client="inert-compatible-pin"}},verify=function() end},
            provider,env.deadline,false)
        assert(not ok and not started.B and record.phase=="verify-role-barrier","Protocol refusal escaped actual supervisor")
        assert(record.failureCode==case.code and code_at_release==case.code and record.providerFailure==report_at_release)
        assert(not started[case.continuity and "Host" or "Incompatible"].barriers or
            not started[case.continuity and "Host" or "Incompatible"].barriers[case.continuity and "protocol-host-after" or "protocol-refusal"],
            "Refused Protocol boundary published a role barrier")
        local primary=case.earlier_cause or first_reason
        local terminal=primary..(case.dirty and "; Provider session release remains unconfirmed" or "")
        assert(record.primaryFailure.phase=="verify-role-barrier" and record.primaryFailure.reason==primary and
            current.launch_failure==terminal and tostring(why):find(terminal,1,true))
        assert(record.released==(not case.dirty))
        local cleaned=case.continuity and "A,Host" or "Incompatible,A,Host"
        local events=case.continuity and "cancel-Host,cancel-A,finish-A,finish-Host,drain,release" or
            "cancel-Host,cancel-A,cancel-Incompatible,finish-Incompatible,finish-A,finish-Host,drain,release"
        assert(table.concat(record.cleaned,",")==cleaned and table.concat(teardown,",")==events)
        if case.predicate then
            assert(clock_reads==1 and f.clock_reads[1]==case.observed_ms,"Failure clock was sampled again or after projection")
            assert(exact(report_at_release,expected_report(f,case)),"Live Protocol provider failure fields differ")
        else
            assert(report_at_release==nil,"Invalid or secondary diagnostic emitted a provider object")
        end
        record.providerCleanup=status.cleanup_observation(current.daybreak_preparation_result,current.daybreak_release_result)
        record.result="fail"
        current.write_prefix=session.prefix_writer(ctx.root,data)
        local launcher_file=path.join(folder,"launcher.json")
        local receipt_file=path.join(folder,"result.json")
        local persisted,receipt=status.publish(current.launch_failure,record,function(value)
            return launch.write_manifest(current,value)
        end,function(value) data.write(receipt_file,value);return true end)
        local saved=data.read(launcher_file)
        assert(persisted==terminal and receipt.error==terminal and receipt.result=="fail" and receipt.exitCode==1 and
            receipt.launcherSha256==hash.sha256(launcher_file):upper() and exact(data.read(receipt_file),receipt))
        assert(saved.failureCode==case.code and saved.primaryFailure.reason==primary and
            saved.primaryFailure.phase=="verify-role-barrier" and exact(saved.providerFailure,report_at_release))
        if case.dirty then
            assert(exact(saved.providerCleanup,{release="unconfirmed",unresolved={connection=true}}))
        else assert(saved.providerCleanup==nil) end
        for _,file in ipairs({launcher_file,receipt_file}) do
            local raw=io.readfile(file,{encoding="binary"})
            assert(not raw:find("WS309 private",1,true) and not raw:find("inert retained refusal row",1,true) and
                not raw:find("inert cached Host commit",1,true) and not raw:find(folder,1,true),"Private details escaped Protocol reporting")
        end
    end

    local function reported(options,predicate,code)
        options.predicate,options.code=predicate,code
        options.clock_step,options.projection_delay=7,31
        options.observed_ms=options.observed_ms or 1000
        received(options)
    end
    reported({id="cutoff-equal-and-wall",missing=true,host_tick=800,until_time=1000,decision_tick=800,dirty=true},
        "protocol-cutoff-without-event",cutoff_code)
    reported({id="cutoff-above",missing=true,host_tick=801,decision_tick=801},"protocol-cutoff-without-event",cutoff_code)
    reported({id="wait-missing",missing=true,host_tick=799,until_time=1000},"protocol-wait-expired",wait_code)
    reported({id="wait-selected",selected=true,host_tick=802,until_time=1000},"protocol-wait-expired",wait_code)
    reported({id="continuity-equal",continuity=true,selected=true,host_tick=794,row={tick=793},decision_tick=800,observed_ms=1007},
        "protocol-continuity-exhausted",continuity_code)
    reported({id="continuity-above",continuity=true,selected=true,host_tick=793,row={tick=795},decision_tick=801,observed_ms=1007},
        "protocol-continuity-exhausted",continuity_code)
    reported({id="unavailable-host",missing=true,host_tick=800,unavailable_sample=true,decision_tick=800},
        "protocol-cutoff-without-event",cutoff_code)
    for _,case in ipairs({
        {id="crossed-host",crossed_sample=true},{id="invalid-digest",invalid_digest=true},{id="projection-throw",projection_throw=true},
        {id="earlier-unclassified",earlier_code="unclassified"},{id="earlier-fixed-code",earlier_code="session-deadline-expired"},
        {id="earlier-context-cause",earlier_cause="Session deadline expired",code="session-deadline-expired"}
    }) do
        case.missing,case.host_tick,case.code=true,800,case.code or case.earlier_code or cutoff_code
        received(case)
    end
    received({id="wait-fallback-selected",host_tick=799,until_time=1000,projection_throw=true,code=wait_code})
    received({id="wait-fallback-missing",host_tick=799,until_time=1000,missing=true,projection_throw=true,code=wait_code})
    for _,field in ipairs({"providerFailure","primaryFailure"}) do
        local f=refusal_fixture({missing=true,host_tick=800})
        local prior={source="existing controlled failure"}
        f.env.ctx.launch_record[field]=prior
        refused(cutoff_text,f.run)
        assert(f.env.ctx.launch_record[field]==prior and f.env.ctx.launch_record.failureCode==nil and f.projections==0,
            "Reporter replaced prior "..field)
    end
    local crossed=refusal_fixture({missing=true,host_tick=800})
    crossed.env.original_attempts.Incompatible.source.capture=string.rep("B",32)
    refused(cutoff_text,crossed.run)
    assert(crossed.env.ctx.launch_record.providerFailure==nil and crossed.env.ctx.launch_record.failureCode==nil)
    local replacement={}
    local swapped=refusal_fixture({missing=true,host_tick=800,on_projection=function(current) current.launch_record=replacement end})
    local abandoned=swapped.env.ctx.launch_record
    refused(cutoff_text,swapped.run)
    assert(swapped.env.ctx.launch_record==replacement and replacement.providerFailure==nil and replacement.failureCode==nil and
        abandoned.providerFailure==nil and abandoned.failureCode==nil,"Reporter published to a replaced destination")
    local during=refusal_fixture({missing=true,host_tick=800,on_projection=function(current) current.launch_failure="Session deadline expired" end})
    refused(cutoff_text,during.run)
    assert(during.env.ctx.launch_failure=="Session deadline expired" and during.env.ctx.launch_record.providerFailure==nil and
        during.env.ctx.launch_record.failureCode==nil,"Reporter shadowed a cause established during projection")
    local invalid=refusal_fixture({missing=true,host_tick=800})
    invalid.env.ctx.launch_record=false
    refused(cutoff_text,invalid.run)
    assert(invalid.env.ctx.launch_record==false and invalid.projections==0,"Reporter used a non-table destination")
    local writes=0
    local metatable={__metatable=false,__newindex=function() writes=writes+1;raise("WS309 private destination setter") end}
    local initial=refusal_fixture({missing=true,host_tick=800})
    debug.setmetatable(initial.env.ctx.launch_record,metatable)
    refused(cutoff_text,initial.run)
    assert(writes==0 and initial.projections==0 and initial.env.ctx.launch_record.providerFailure==nil and
        initial.env.ctx.launch_record.failureCode==nil,"Reporter used a protected destination at entry")
    local changed=refusal_fixture({missing=true,host_tick=800,on_projection=function(current)
        debug.setmetatable(current.launch_record,metatable)
    end})
    refused(cutoff_text,changed.run)
    assert(writes==0 and changed.projections==1 and changed.env.ctx.launch_record.providerFailure==nil and
        changed.env.ctx.launch_record.failureCode==nil,"Reporter partially published after the destination became protected")
    local clock=refusal_fixture({missing=true,host_tick=800})
    clock.env.os.mclock=function() return math.huge end
    refused(cutoff_text,clock.run)
    assert(clock.env.ctx.launch_record.providerFailure==nil and clock.env.ctx.launch_record.failureCode==nil,
        "Reporter published a nonfinite clock")
    refused(wait_text,refusal_fixture({missing=true,host_tick=799,until_time=1000}).run)
    refused(continuity_text,refusal_fixture({host_tick=794,row={tick=793}}).continuity)
    return true
end
