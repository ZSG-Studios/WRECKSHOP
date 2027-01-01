-- Full retirement rejection, ordered dispatch and first-cause persistence.
local callee={}
do
    -- Actual Full retirement callee plus actual launcher call seam, inert inputs only.
    -- Assembly API: bind(ctx,sources), exercise(ctx,sources), check(ctx,work,sources).
    -- sources={full=<complete text>,launcher=<complete text>}; no private path dependency.
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local error=import("lib.lua.error",{anonymous=true})

    local function slice(source,first,last)
        local begin=assert(source:find(first,1,true),"Missing actual Full start boundary")
        assert(not source:find(first,begin+#first,true),"Ambiguous actual Full start boundary")
        local after=assert(source:find(last,begin+#first,true),"Missing actual Full end boundary")
        assert(not source:find(last,after+#last,true),"Ambiguous actual Full end boundary")
        return source:sub(begin,after-1)
    end

    local function compile(source,names,tail)
        local declarations={}
        for _,name in ipairs(names) do declarations[#declarations+1]="local "..name.."=env."..name end
        return assert(("function(env)\n"..table.concat(declarations,"\n").."\n"..source.."\n"..tail.."\nend"):deserialize(),
            "Actual Full callable factory did not compile")
    end

    local function fixture(crash)
        local name=crash and "b-crash-away" or "b-clean-away"
        local selected={kind="laneCommit",tick=4755,sequence=40,snapshotStatus="observed",snapshot={},
            originalRaw="fixture selected 4755",originalRef="/inert/Host.trace.jsonl.authority.jsonl:41"}
        local cached={kind="laneCommit",tick=4818,sequence=50,snapshotStatus="observed",snapshot={},
            originalRaw="fixture cached 4818",originalRef="/inert/Host.trace.jsonl.authority.jsonl:51"}
        local records={
            Host={role="Host",attempt=1,pid=11,native_capture=string.rep("1",32),identity=101,
                authority="/inert/Host.trace.jsonl.authority.jsonl",latest_tick=4818},
            B={role="B",attempt=1,pid=12,native_capture=string.rep("2",32),identity=102,
                baselineEpoch="1",stop={verdict="client-local-disconnect"}},
            BClean={role="BClean",attempt=2,pid=13,native_capture=string.rep("3",32),identity=103,
                baselineEpoch="2",stop={verdict="crash-exit"}},
            BCrash={role="BCrash",attempt=3,pid=14,native_capture=string.rep("4",32),identity=104,
                baselineEpoch="3",stop={verdict="crash-exit"}},
        }
        local admission={peer=crash and 202 or 201,player=2,sequence=10,tick=3300}
        local retired={kind="retiredPeer",epoch=crash and "2" or "1",peer=admission.peer,player=admission.player,
            sequence=30,tick=crash and 4439 or 4755,reason=crash and "timeout" or "clean",
            timeoutSeconds=10,idleMilliseconds=10000}
        local signal={SourceRole="Host",Tick=4755,Kind=crash and "ConfirmedTickAfterPeerExpiry" or "ConfirmedTick"}
        if crash then signal.RequiresPeerExpiry={Player="B",Attempt=2,ProcessRole="BClean",TimeoutSeconds=10,BeforeTick=4440} end
        local plan={AnchorTick=1000,Signals={[name]=signal}}
        local obs={admissions={[retired.epoch]=admission},journal={[30]=retired,[40]=selected,[50]=cached},
            commits={[4755]=selected,[4818]=cached},decimal=tostring}
        local f={crash=crash,name=name,plan=plan,records=records,sample=selected,obs=obs,retired=retired,
            admission=admission,events={},successors=0,ctx={launch_record={}},deadline=9000,run=900,label="fixture-full"}
        f.env={input={mode="Full"},name=name,provider={plan=plan},records=records,sample=selected,obs=obs,
            role="Host",attempt=1,pid=11,capture=records.Host.native_capture,limit=f.deadline}
        function f.report(predicate,...)
            f.events[#f.events+1]={predicate=predicate,args={...}}
        end
        return f
    end

    -- Expose actual callables so the independently owned provider reporter fixture
    -- can inject its actual full_retirement_failure into caller(env), without copying
    -- the callee or callback invocation. All context operands are exact env identities.
    function callee.bind(ctx,sources)
        assert(type(sources)=="table" and type(sources.full)=="string" and type(sources.launcher)=="string")
        local one=slice(sources.full,"local function one(rows,test,on_duplicate)","local function equal(a,b)")
        local decision=slice(sources.full,"function retirement(name,plan,records,sample,obs,report_failure)",
            "function open(ctx,input,core,obs,records,phases,run,host,label,io_owner)")
        local callee=compile("local retirement\n"..one..decision,{"assert","type","pairs","pcall"},"return retirement")
            ({assert=assert,type=type,pairs=pairs,pcall=pcall})
        local call=slice(sources.launcher,
            '        if input.mode=="Full" and (name=="b-clean-away" or name=="b-crash-away") then',
            '        elseif input.mode=="Full" and name=="fresh-worker-control" then')
        local caller=compile(call.."\nend",{"input","name","full_module","provider","records","sample","obs",
            "full_retirement_failure","role","attempt","pid","capture","limit"},"return true")
        return {retirement=callee,caller=caller,new_fixture=fixture}
    end

    local function attach(api,f,reporter)
        f.env.full_module={retirement=api.retirement}
        f.env.full_retirement_failure=reporter or f.report
    end

    local function success(api,f)
        attach(api,f)
        assert(api.caller(f.env)==true and #f.events==0,"Valid Full retirement emitted failure")
        assert(api.retirement(f.name,f.plan,f.records,f.sample,f.obs)==f.retired,"Actual callee returned another retirement")
    end

    local function refusal(api,f,message,predicate,reporter)
        attach(api,f,reporter)
        local ok,problem=pcall(function()
            api.caller(f.env)
            -- Only a returned callable can continue. The aggregate separately proves
            -- real supervisor/role-order successors; this sentinel has no role API.
            f.successors=f.successors+1
        end)
        assert(not ok and tostring(problem):find(message,1,true),"Wrong actual Full refusal: "..tostring(problem))
        assert(f.successors==0,"Failed actual retirement call returned to its continuation")
        if predicate then
            assert(#f.events==1 and f.events[1].predicate==predicate,"Actual Full decision changed compound enum")
            local a=f.events[1].args
            assert(a[1]==f.name and a[2]=="Host" and a[3]==1 and a[4]==11 and a[5]==f.records.Host.native_capture and
                a[6]==f.deadline and a[7]==f.sample,"Actual caller callback crossed bound operands")
        else assert(#f.events==0,"Unattributed operand failure invented a diagnostic enum") end
    end

    function callee.exercise(ctx,sources)
        local api=callee.bind(ctx,sources)
        success(api,fixture(false)) -- clean equality: retired.tick==selected.tick
        local before=fixture(false);before.retired.tick=before.sample.tick-1;success(api,before)
        local late=fixture(false);late.retired.tick=4756
        refusal(api,late,"original Full stop/retirement tuple differs","full-retirement-tuple")
        local historical=fixture(false);historical.retired.tick=4816
        refusal(api,historical,"original Full stop/retirement tuple differs","full-retirement-tuple")
        assert(historical.sample.tick==4755 and historical.records.Host.latest_tick==4818,"Distinct Full source ticks collapsed")

        local mutations={
            function(f) f.records.B.stop=nil end,
            function(f) f.records.B.stop.verdict="crash-exit" end,
            function(f) f.retired.peer=999 end,
            function(f) f.retired.player=999 end,
            function(f) f.retired.sequence=f.admission.sequence end,
            function(f) f.retired.reason="timeout" end,
            function(f) f.retired.tick=f.sample.tick+1 end,
            function(f) f.retired.peer=999;f.retired.player=999;f.retired.reason="other" end,
        }
        for _,change in ipairs(mutations) do
            local f=fixture(false);change(f)
            refusal(api,f,"original Full stop/retirement tuple differs","full-retirement-tuple")
        end
        success(api,fixture(false)) -- prove restored fixture assumptions after negatives

        success(api,fixture(true)) -- strict expiry before AnchorTick+3440
        for _,change in ipairs({
            function(f) f.retired.tick=f.plan.AnchorTick+3440 end,
            function(f) f.retired.tick=f.plan.AnchorTick+3441 end,
            function(f) f.retired.timeoutSeconds=9 end,
            function(f) f.retired.idleMilliseconds=9999 end,
        }) do
            local f=fixture(true);change(f)
            refusal(api,f,"original Full peer expiry deadline/evidence differs","full-crash-timeout-evidence")
        end
        local crash_tuple=fixture(true);crash_tuple.records.BClean.stop.verdict="client-local-disconnect"
        refusal(api,crash_tuple,"original Full stop/retirement tuple differs","full-retirement-tuple")
        local missing=fixture(false);missing.obs.journal[30]=nil
        refusal(api,missing,"original Full peer retirement missing","full-retirement-missing")
        local duplicate=fixture(false);duplicate.obs.journal[31]=duplicate.retired
        refusal(api,duplicate,"ambiguous original Full occurrence","full-retirement-ambiguous")

        -- Protected callbacks cannot replace any original failing assertion.
        for _,kind in ipairs({"missing","tuple","expiry","duplicate"}) do
            local f=fixture(kind=="expiry")
            local expected
            if kind=="missing" then f.obs.journal[30]=nil;expected="original Full peer retirement missing"
            elseif kind=="tuple" then f.retired.peer=999;expected="original Full stop/retirement tuple differs"
            elseif kind=="expiry" then f.retired.tick=4440;expected="original Full peer expiry deadline/evidence differs"
            else f.obs.journal[31]=f.retired;expected="ambiguous original Full occurrence" end
            local calls=0
            refusal(api,f,expected,nil,function() calls=calls+1;error("inert reporter throw",0) end)
            assert(calls==1,"Protected reporter occurrence changed")
        end
        -- Operand evaluation throws BEFORE report: no imaginary first failed term.
        local operand=fixture(false)
        operand.obs.decimal=function(value) if value==operand.retired.peer then error("inert operand throw",0) end;return tostring(value) end
        refusal(api,operand,"inert operand throw",nil)
        local expiry_operand=fixture(true);expiry_operand.retired.idleMilliseconds=nil
        attach(api,expiry_operand)
        local expiry_ok=pcall(function() api.caller(expiry_operand.env);expiry_operand.successors=expiry_operand.successors+1 end)
        assert(not expiry_ok and #expiry_operand.events==0 and expiry_operand.successors==0,
            "Thrown expiry operand invented a fixed failed term or successor")
        local absent=fixture(false);absent.records.B=nil
        attach(api,absent)
        local ok=pcall(api.caller,absent.env)
        assert(not ok and #absent.events==0,"Missing original role invented a Full enum")
        local admission=fixture(false);admission.obs.admissions["1"]=nil
        attach(api,admission)
        ok=pcall(api.caller,admission.env)
        assert(not ok and #admission.events==0,"Missing original admission invented a Full enum")
        success(api,fixture(true))
        return true
    end

    function callee.check(ctx,work,sources)
        assert(not ctx.cancelled(),"Full callee controls cancelled")
        sources=sources or {
            full=assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/daybreak/full.lua"),{encoding="binary"})),
            launcher=assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/daybreak/launch.lua"),{encoding="binary"})),
        }
        assert(callee.exercise(ctx,sources))
        assert(not ctx.cancelled(),"Full callee controls cancelled")
        return true
    end
end

local reporter={}
do
    -- PRIVATE UNAPPLIED DRAFT. No fixture body runs at module load.
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local error=import("lib.lua.error",{anonymous=true})
    local next=import("lib.lua.next",{anonymous=true})
    local codes={
     ["full-retirement-missing"]="original-full-peer-retirement-missing",
     ["full-retirement-tuple"]="original-full-stop-retirement-tuple-differs",
     ["full-crash-timeout-evidence"]="original-full-peer-expiry-deadline-evidence-differs",
     ["full-retirement-ambiguous"]="ambiguous-original-full-occurrence"}

    local function extract(source)
     local a="    local function full_retirement_failure(predicate,name,role,attempt,pid,capture,limit,selected)"
     local b="    local function scan()"
     local first=assert(source:find(a,1,true),"Missing actual reporter")
     assert(not source:find(a,first+#a,true),"Ambiguous actual reporter")
     local last=assert(source:find(b,first+#a,true),"Missing reporter end")
     assert(not source:find(b,last+#b,true),"Ambiguous reporter end")
     local pin_start=assert(source:find("local function pin(v)",1,true),"Missing actual pin")
     local pin_end=assert(source:find("local function ordinary(file)",pin_start,true),"Missing actual pin end")
     local actor_start=assert(source:find("    local function observed_actor(role)",pin_end,true),"Missing actual actor")
     local actor_end=assert(source:find("    local function protocol_failure(",actor_start,true),"Missing actual actor end")
     local names={"pcall","os","ctx","type","debug","assert","math","path","input","special","label","run","provider","obs","records","deadline","original_attempts","captures","json","actor_probe"}
     local aliases={}
     for _,name in ipairs(names) do aliases[#aliases+1]="local "..name.."=env."..name end
     return assert(("function(env)\n"..table.concat(aliases,"\n").."\n"..source:sub(pin_start,pin_end-1)..source:sub(actor_start,actor_end-1).."local actual_actor=observed_actor\nlocal function observed_actor(role) actor_probe(role);return actual_actor(role) end\n"..source:sub(first,last-1).."\nreturn full_retirement_failure\nend"):deserialize(),"Reporter factory did not compile")
    end

    local function extract_caller(source)
     local a='        if input.mode=="Full" and (name=="b-clean-away" or name=="b-crash-away") then'
     local b='        elseif input.mode=="Full" and name=="fresh-worker-control" then'
     local first=assert(source:find(a,1,true),"Missing actual Full caller")
     assert(not source:find(a,first+#a,true),"Ambiguous actual Full caller")
     local last=assert(source:find(b,first+#a,true),"Missing actual Full caller end")
     assert(not source:find(b,last+#b,true),"Ambiguous actual Full caller end")
     local names={"input","name","full_module","provider","records","sample","obs","full_retirement_failure","role","attempt","pid","capture","limit"}
     local aliases={}
     for _,name in ipairs(names) do aliases[#aliases+1]="local "..name.."=env."..name end
     return assert(("function(env)\n"..table.concat(aliases,"\n").."\n"..source:sub(first,last-1).."\nend\nend"):deserialize(),"Actual Full caller factory did not compile")
    end

    function reporter.fixture(ctx,work,source_override,options)
     options=options or {}
     local source=source_override or assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/daybreak/launch.lua"),{encoding="binary"}))
     local json=import("core.base.json",{anonymous=true})
     local bytes=import("core.base.bytes",{anonymous=true})
     local f={now=100,clock_reads=0,projections=0,digests=0}
     local current=options.current or {root=ctx.root,work_dir=work,launch_record={phase="verify-role-barrier",processes={}}}
     assert(type(current.launch_record)=="table","Actual supplied record required")
     local records,captures,originals,actors={},{},{},{}
     for _,s in ipairs({{"Host",1,111,1001,"a"},{"B",1,222,1002,"b"},{"BClean",2,333,1003,"c"}}) do
      local role,attempt,pid,identity,capture=s[1],s[2],s[3],s[4],string.rep(s[5],32)
      records[role]={attempt=attempt,pid=pid,native_capture=capture,identity=identity,baselineEpoch=role.."-epoch",stop={verdict=role=="BClean" and "crash-exit" or "client-local-disconnect"}}
      captures[role]=identity;actors[role]={role=role,attempt=attempt,pid=pid,capture=capture,identity=identity}
      originals[role]={source={role=role,attempt=attempt,pid=pid,capture=capture,directory="roles/"..role}}
     end
     local tick,latest=options.tick or 4755,options.latest_tick or 4818
     records.Host.authority=path.join(work,"Host.trace.jsonl.authority.jsonl");records.Host.latest_tick=latest
     local selected={kind="laneCommit",tick=tick,sequence=20,originalRaw="fixture-selected-"..tick}
     local cached={kind="laneCommit",tick=latest,sequence=30,originalRaw="fixture-cached-"..latest}
     for _,row in ipairs({selected,cached}) do row.originalRef=records.Host.authority..":"..(row.sequence+1) end
     local crash=options.crash==true;local name=crash and "b-crash-away" or "b-clean-away"
     local signal={SourceRole="Host",Tick=tick,Kind=crash and "ConfirmedTickAfterPeerExpiry" or "ConfirmedTick"}
     if crash then signal.RequiresPeerExpiry={Player="B",Attempt=2,ProcessRole="BClean",TimeoutSeconds=10,BeforeTick=6141} end
     local obs={decimal=tostring,commits={[tick]=selected,[latest]=cached},journal={[20]=selected,[30]=cached},admissions={[records.B.baselineEpoch]={peer=201,player=7,sequence=1},[records.BClean.baselineEpoch]={peer=202,player=8,sequence=2}}}
     local env={pcall=pcall,type=type,assert=assert,math=math,path=path,debug=debug,json=json,ctx=current,input={mode="Full"},label="fixture-full",run=91,provider={plan={AnchorTick=2701,Signals={[name]=signal}}},records=records,obs=obs,deadline=10000,original_attempts=originals,captures=captures}
     env.os={mclock=function() f.clock_reads=f.clock_reads+1;if options.clock_throw then error("fixture-clock-private",0) end;return options.clock_value or f.now end}
     env.actor_probe=function(role)
      f.projections=f.projections+1;f.now=f.now+7
      if options.on_actor then options.on_actor(f,role) end
      if options.actor_throw then error("fixture-actor-private",0) end
     end
     obs.digest=function(raw)
      f.digests=f.digests+1;f.now=f.now+11
      if options.on_digest then options.on_digest(f,raw) end
      if options.digest_throw then error("fixture-digest-private",0) end
      if options.bad_digest then return "invalid-digest" end
      return hash.sha256(bytes.new(raw)):upper()
     end
     f.env,f.ctx,f.record,f.actors,f.signal,f.selected,f.cached=env,current,current.launch_record,actors,signal,selected,cached
     f.call={name=name,role="Host",attempt=1,pid=111,capture=actors.Host.capture,limit=10000,selected=selected}
     local factory=extract(source)
     local reporter
     function f.run(predicate)
      reporter=reporter or factory(env)
      local c=f.call
      local ok,why=pcall(reporter,predicate,c.name,c.role,c.attempt,c.pid,c.capture,c.limit,c.selected)
      assert(ok,"Reporter replaced original cause: "..tostring(why))
      return current.launch_record
     end
     return f
    end

    function reporter.persistence_cases(ctx,source_override)
     local full=import("tools.pipeline.domains.daybreak.full",{rootdir=ctx.root,anonymous=true})
     local source=source_override or assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/daybreak/launch.lua"),{encoding="binary"}))
     local caller=extract_caller(source)
     local rows={}
     for _,predicate in ipairs({"full-retirement-missing","full-retirement-tuple","full-crash-timeout-evidence","full-retirement-ambiguous"}) do
      local selected=predicate
      for _,dirty in ipairs({false,true}) do
       rows[#rows+1]={name=selected..(dirty and "-cleanup" or "-clean"),expectedCode=codes[selected],expectedPredicate=selected,cleanupFailure=dirty,
        invoke=function(current)
         local f=reporter.fixture(ctx,assert(current.work_dir),source,{current=current,crash=selected=="full-crash-timeout-evidence"})
         local candidate=selected=="full-crash-timeout-evidence" and "BClean" or "B"
         local epoch=f.env.records[candidate].baselineEpoch
         local admission=f.env.obs.admissions[epoch]
         if selected~="full-retirement-missing" then
          f.env.obs.journal[40]={kind="retiredPeer",epoch=epoch,peer=admission.peer,player=admission.player,sequence=40,
           tick=selected=="full-retirement-tuple" and 4816 or 4754,reason=candidate=="BClean" and "timeout" or "clean",timeoutSeconds=10,idleMilliseconds=9999}
          if selected=="full-retirement-ambiguous" then
           f.env.obs.journal[41]={kind="retiredPeer",epoch=epoch,peer=admission.peer,player=admission.player,sequence=41,tick=4754,reason="clean"}
          end
         end
         current.fixture_full_reporter=f;current.fixture_full_caller_invoked=true;current.fixture_full_retirement_invoked=true
         local c=f.call
         local joined={input=f.env.input,name=c.name,full_module={retirement=full.retirement},provider=f.env.provider,
          records=f.env.records,sample=f.selected,obs=f.env.obs,role=c.role,attempt=c.attempt,pid=c.pid,capture=c.capture,limit=c.limit}
         joined.full_retirement_failure=function(predicate,name,role,attempt,pid,capture,limit,sample)
          assert(predicate==selected,"Actual callee selected unexpected predicate")
          assert(name==c.name and role==c.role and attempt==c.attempt and pid==c.pid and capture==c.capture and limit==c.limit and sample==f.selected,
           "Actual Full caller crossed the original reporter context")
          current.fixture_full_callback_invoked=true
          f.run(predicate)
         end
         return caller(joined)
        end}
      end
     end
     return rows
    end

    local function silent(f,predicate)
     f.run(predicate or "full-retirement-tuple")
     assert(f.record.providerFailure==nil and f.record.failureCode==nil,"Invalid input published diagnostics")
    end

    function reporter.check(ctx,work,source_override)
     assert(type(debug.getmetatable)=="function" and type(debug.setmetatable)=="function","Actual debug collaborator required")
     local json=import("core.base.json",{anonymous=true})
     local data=import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
     local function fresh(options) return reporter.fixture(ctx,work,source_override,options) end
     for _,spec in ipairs({{"full-retirement-missing",false,false},{"full-retirement-tuple",false,true},{"full-retirement-ambiguous",false,json.purenull},{"full-crash-timeout-evidence",true,true}}) do
      local f=fresh({crash=spec[2]});f.run(spec[1])
      local row=assert(f.record.providerFailure,"Actual reporter did not publish")
      assert(f.record.failureCode==codes[spec[1]] and row.predicate==spec[1] and row.phase=="verify-role-barrier")
      assert(row.clock.failureObservedMs==100 and f.now>100 and f.clock_reads==1 and row.clock.source=="xmake-os.mclock-ms" and row.clock.sampleKind=="failed-decision-reporter-entry")
      assert(row.actor.role=="Host" and row.host.pid==111 and row.candidate.role==(spec[2] and "BClean" or "B") and row.candidate.attempt==(spec[2] and 2 or 1))
      assert(row.selectedSample.tick==4755 and row.hostSample.tick==4818 and row.selectedSample.sequence==20 and row.hostSample.sequence==30 and row.selectedSample.retainedRawSha256~=row.hostSample.retainedRawSha256)
      assert(row.selectedSample.source=="Host.trace.jsonl.authority.jsonl" and row.selectedSample.ref=="Host.trace.jsonl.authority.jsonl:21" and row.hostSample.ref=="Host.trace.jsonl.authority.jsonl:31")
      assert(row.limits.tick==4755 and row.limits.comparison=="le" and row.limits.observedComparisonTick==json.purenull and row.limits.wallDeadlineMs==json.purenull and row.limits.sessionDeadlineMs==10000)
      assert(row.ownerState.selectedEventPresent==spec[3] and row.ownerState.issuedEvidenceId==json.purenull)
      if spec[2] then assert(row.limits.peerExpiry.beforeTick==6141 and row.limits.peerExpiry.comparison=="lt" and row.limits.peerExpiry.timeoutSeconds==10 and row.limits.peerExpiry.minimumIdleMilliseconds==10000)
      else assert(row.limits.peerExpiry==json.purenull) end
      local raw=json.encode(f.record,{pure=true,orderkeys=true})
      local saved=data.decode(raw,"inert reporter roundtrip")
      assert(saved.failureCode==codes[spec[1]] and saved.providerFailure.clock.failureObservedMs==100 and saved.providerFailure.selectedSample.tick==4755 and saved.providerFailure.hostSample.tick==4818)
      assert(not raw:find(work,1,true) and not raw:find("fixture-selected-4755",1,true),"Private source escaped projection")
      local first=f.record.providerFailure;f.run("full-retirement-missing")
      assert(f.record.providerFailure==first and f.projections==2,"Reporter overwrote first object")
     end
     local absent=fresh();absent.env.obs.commits[4818]=nil;absent.run("full-retirement-missing")
     assert(absent.record.providerFailure.hostSample==json.purenull and absent.record.providerFailure.hostSampleStatus=="unavailable")
     local mutations={
      function(f) f.call.name="unrelated" end,function(f) f.env.input.mode="Protocol" end,function(f) f.env.special={} end,
      function(f) f.call.role="B" end,function(f) f.call.attempt=2 end,function(f) f.call.pid=112 end,
      function(f) f.call.capture=string.rep("d",32) end,function(f) f.call.limit=9999 end,
      function(f) f.env.run=0 end,function(f) f.env.label="private/path" end,
      function(f) f.signal.Kind="FirstBaseline" end,function(f) f.signal.SourceRole="B" end,
      function(f) f.call.selected={} end,function(f) f.env.obs.journal[20]={} end,
      function(f) f.selected.originalRaw=nil end,function(f) f.selected.originalRef="wrong:21" end,
      function(f) f.env.records.Host.authority=path.join(path.directory(work),"outside.jsonl") end,
      function(f) f.env.original_attempts.Host.source.capture=string.rep("e",32) end,
      function(f) f.env.original_attempts.B.source.pid=999 end,function(f) f.env.original_attempts.B.source.role="BCrash" end,
      function(f) f.env.records.Host.identity=999 end,function(f) f.env.records.Host.latest_tick=-1 end,
      function(f) f.cached.tick=4817 end}
     for _,change in ipairs(mutations) do local f=fresh();change(f);silent(f) end
     for _,o in ipairs({{clock_throw=true},{clock_value=math.huge},{clock_value=-1},{actor_throw=true},{digest_throw=true},{bad_digest=true}}) do silent(fresh(o)) end
     silent(fresh(),"unknown-enum");silent(fresh(),"full-crash-timeout-evidence")
     for _,change in ipairs({function(f) f.env.records.BClean.attempt=3 end,function(f) f.signal.RequiresPeerExpiry.BeforeTick=6142 end,function(f) f.signal.RequiresPeerExpiry.ProcessRole="BCrash" end,function(f) f.signal.RequiresPeerExpiry.TimeoutSeconds=11 end}) do
      local f=fresh({crash=true});change(f);silent(f,"full-crash-timeout-evidence")
     end
     for _,field in ipairs({"providerFailure","primaryFailure","failureCode"}) do
      for _,value in ipairs({"unclassified","existing-fixed",{existing=true}}) do
       local f=fresh();f.record[field]=value;f.run("full-retirement-tuple")
       assert(f.record[field]==value and f.projections==0,"Prior cause was replaced")
      end
     end
     local cause=fresh();cause.ctx.launch_failure="existing";cause.run("full-retirement-tuple")
     assert(cause.ctx.launch_failure=="existing" and cause.projections==0 and cause.record.providerFailure==nil)
     for _,value in ipairs({false,true,"invalid"}) do local f=fresh();f.ctx.launch_record=value;silent(f);assert(f.ctx.launch_record==value and f.projections==0) end
     local writes=0
     local mt={__metatable=false,__newindex=function() writes=writes+1;error("fixture-private-setter",0) end}
     local first=fresh();debug.setmetatable(first.record,mt);silent(first);assert(writes==0 and first.projections==0)
     local changed=fresh({on_actor=function(f) debug.setmetatable(f.record,mt) end});silent(changed);assert(writes==0)
     local replacement={};local swapped=fresh({on_actor=function(f) f.ctx.launch_record=replacement end})
     silent(swapped);assert(next(replacement)==nil and swapped.record.providerFailure==nil)
     for _,field in ipairs({"launch_failure","failureCode","primaryFailure","providerFailure"}) do
      local marker={preserved=true}
      local f=fresh({on_actor=function(g) if field=="launch_failure" then g.ctx.launch_failure=marker else g.record[field]=marker end end})
      f.run("full-retirement-tuple")
      assert((field=="launch_failure" and f.ctx.launch_failure or f.record[field])==marker)
      if field~="providerFailure" then assert(f.record.providerFailure==nil) end
     end
     return true
    end
end

local dispatch={}
do
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local error=import("lib.lua.error",{anonymous=true})
    local function slice(source,first,last)
        local a=assert(source:find(first,1,true),"Missing actual dispatch start")
        local b=assert(source:find(last,a+#first,true),"Missing actual dispatch end")
        assert(not source:find(first,a+#first,true) and not source:find(last,b+#last,true),"Ambiguous dispatch slice")
        return source:sub(a,b-1)
    end

    local function bind(body,names,tail,env)
        local locals={}
        for _,name in ipairs(names) do locals[#locals+1]="local "..name.."=env."..name end
        return assert(("function(env)\n"..table.concat(locals,"\n").."\n"..body.."\n"..tail.."\nend"):deserialize(),
            "Actual dispatch slice did not compile")(env)
    end

    local prefix={
        {"start","Host",1},{"barrier","Host","host-ready"},{"start","Blank",1},
        {"barrier","Blank","blank-menu-camera"},{"stop","Blank","Clean"},{"start","A",1},
        {"barrier","A","a-exit"},{"start","B",1},{"barrier","B","b-first-join"},
        {"barrier","Host","fresh-worker-control"},{"stop","B","Clean"}
    }
    local crash_prefix={
        {"barrier","Host","b-clean-away"},{"start","BClean",2},{"barrier","BClean","b-clean-rejoin"},
        {"barrier","Host","b-holds-before-crash"},{"stop","BClean","Crash"}
    }

    function dispatch.check(ctx,work,sources)
        local opts={rootdir=ctx.root,anonymous=true}
        local data=import("tools.pipeline.core.data",opts)
        local full=import("tools.pipeline.domains.daybreak.full",opts)
        local order=import("tools.pipeline.domains.launch.role_order",opts)
        local supervisor=assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/launch/live_roles.lua"),{encoding="binary"}))
        local barrier_body=slice(supervisor,"    local function barrier(role,name)","    local function stop(role,mode)")
        local provider_body=slice(sources.launcher,"    local function wait_signal(name,signal,ops)","    function provider.request_stop(role,mode)")
        for _,case in ipairs({
            {id="clean-equal",tick=4755,latest=4818,retired=4755},
            {id="clean-one-late",tick=4755,latest=4818,retired=4756,predicate="full-retirement-tuple"},
            {id="clean-late-cached",tick=4755,latest=4818,retired=4816,predicate="full-retirement-tuple"},
            {id="crash-before-expiry",crash=true,tick=6175,latest=6176,retired=6140},
            {id="crash-at-expiry",crash=true,tick=6175,latest=6176,retired=6141,predicate="full-crash-timeout-evidence"}
        }) do
            assert(not ctx.cancelled(),"Full dispatch controls cancelled")
            local folder=path.join(work,case.id)
            assert(not os.exists(folder) and not os.islink(folder),"Full dispatch work must be fresh")
            os.mkdir(folder)
            local f=reporter.fixture(ctx,folder,sources.launcher,{crash=case.crash,tick=case.tick,latest_tick=case.latest})
            local candidate=case.crash and "BClean" or "B"
            local successor=case.crash and "BCrash" or "BClean"
            local next_attempt=case.crash and 3 or 2
            local env,c=f.env,f.call
            local epoch=env.records[candidate].baselineEpoch
            local admission=env.obs.admissions[epoch]
            env.obs.journal[40]={kind="retiredPeer",epoch=epoch,peer=admission.peer,player=admission.player,
                sequence=40,tick=case.retired,reason=case.crash and "timeout" or "clean",timeoutSeconds=10,idleMilliseconds=10000}
            env.obs.data=data
            local scans,checks,calls=0,0,0
            env.provider.runtime_signals={}
            env.provider.ops={check=function() checks=checks+1 end}
            env.os.sleep=function() error("Unexpected Full dispatch wait",0) end
            local function report(predicate,name,role,attempt,pid,capture,limit,sample)
                assert(name==c.name and role==c.role and attempt==c.attempt and pid==c.pid and capture==c.capture and
                    limit==c.limit and sample==f.selected,"Actual Full caller crossed reporter context")
                calls=calls+1
                f.run(predicate)
            end
            bind(provider_body,{"assert","math","os","budget","records","provider","scan","obs","ipairs","phases",
                "deadline","input","ctx","path","hash","run","full_module","full_retirement_failure","special",
                "cutoff_observed","raise","visual","core","protocol","pins","rejoin","control_receipts","barrier_evidence"},"",
                {assert=assert,math=math,os=env.os,budget=function() end,records=env.records,
                provider=env.provider,scan=function() scans=scans+1 end,obs=env.obs,ipairs=ipairs,phases={},
                deadline=env.deadline,input=env.input,ctx=f.ctx,path=path,hash=hash,run=env.run,
                full_module=full,full_retirement_failure=report})
            local attempt_record={}
            local barrier=bind(barrier_body,{"assert","active","record","check","provider","deadline","type","input","ctx",
                "observed","os","contact","trial","host_selection","observer","concurrent"},
                "return barrier",{assert=assert,active={Host={attempt=c.attempt,pid=c.pid,capture=c.capture,handle={attempt=attempt_record}}},
                record=f.record,check=function() end,provider=env.provider,deadline=c.limit,type=type,input=env.input,ctx=f.ctx})
            local perform=order.bind({mode="Full"})
            for _,step in ipairs(prefix) do perform(step[1],step[2],step[3],function() end) end
            if case.crash then
                for _,step in ipairs(crash_prefix) do
                    perform(step[1],step[2],step[3],function(role,value,channel)
                        if role=="BClean" and value==2 then assert(channel=="live-crash-second") end
                    end)
                end
            end
            local ok=pcall(perform,"barrier","Host",c.name,barrier)
            assert(scans==1 and checks==1,"Full dispatch did not select the exact registered Host sample")
            local receipt_path=path.join(folder,"daybreak-barrier-1.json")
            if case.predicate then
                assert(not ok and calls==1 and attempt_record.barriers==nil and not os.exists(receipt_path),"Failed Full barrier published success")
                local row=assert(f.record.providerFailure,"Actual Full dispatch lost the diagnostic")
                assert(row.predicate==case.predicate and row.selectedSample.tick==case.tick and
                    row.hostSample.tick==case.latest and row.candidate.role==candidate)
                local started=false
                local allowed,why=pcall(perform,"start",successor,next_attempt,function() started=true end)
                assert(not allowed and not started and tostring(why):find("Unfinished role operation",1,true),
                    "Failed Full barrier admitted a successor")
            else
                assert(ok and calls==0 and f.record.providerFailure==nil and f.record.failureCode==nil,
                    "Valid Full barrier produced a failure")
                local receipt=data.read(receipt_path)
                assert(receipt.name==c.name and receipt.role=="Host" and receipt.attempt==1 and receipt.pid==c.pid and
                    receipt.capture==c.capture and attempt_record.barriers[c.name]==hash.sha256(receipt_path):upper() and
                    receipt.source.tick==case.tick)
                assert(perform("start",successor,next_attempt,function(role,attempt,channel)
                    local expected_channel
                    if not case.crash then expected_channel="live-crash-second" end
                    return role==successor and attempt==next_attempt and channel==expected_channel
                end),"Valid Full barrier did not admit the next role")
            end
        end
        return true
    end
end

local persistence={}
do
    -- Private source-only preparation. The eventual registered owner supplies
    -- actual reporter cases; no private proposal path is a runner dependency.
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local error=import("lib.lua.error",{anonymous=true})

    local function same(left,right)
        if type(left)~=type(right) then return false end
        if type(left)~="table" then return left==right end
        for key,value in pairs(left) do if not same(value,right[key]) then return false end end
        for key in pairs(right) do if left[key]==nil then return false end end
        return true
    end

    local function factory(source,names,exports,values)
        local prefix={}
        for _,name in ipairs(names) do prefix[#prefix+1]="local "..name.."=env."..name end
        local text="function(env)\n"..table.concat(prefix,"\n").."\n"..source.."\n"..exports.."\nend"
        return assert(text:deserialize(),"Actual persistence source factory did not compile")(values)
    end

    local function supervisor_tail(source_ctx,ctx,actual,record,cause,cleanup_failure)
        local marker="    if not ok then\n        if pending_paired_timing then"
        local first=assert(actual:find(marker,1,true),
            "Actual supervisor failure boundary missing")
        assert(not actual:find(marker,first+#marker,true),"Actual supervisor failure boundary ambiguous")
        local ending=assert(actual:match("()\nend%s*$"),"Actual supervisor final boundary missing")
        local body=actual:sub(first,ending-1)
        local status=import("tools.pipeline.domains.launch.status",{rootdir=source_ctx.root,anonymous=true})
        local reason=import("tools.pipeline.domains.launch.reason",{rootdir=source_ctx.root,anonymous=true})
        local data=import("tools.pipeline.core.data",{rootdir=source_ctx.root,anonymous=true})
        local tail=factory(body,
            {"ok","pending_paired_timing","record","type","os","reason","first","ctx","cause","early_startup",
             "ipairs","ordered","active","pcall","table","status","provider","data","raise","collection","host_selection"},
            "",{ok=false,record=record,type=type,os=os,reason=reason,ctx=ctx,cause=cause,ipairs=ipairs,
             ordered={},active={},pcall=pcall,table=table,status=status,data=data,
             provider={drain_workers=function() return not cleanup_failure end,release=function()
                 if cleanup_failure then
                     ctx.daybreak_release_result={complete=false,failures={"original Full data cleanup unresolved"}}
                     return false
                 end
                 return true
             end},
             raise=function(format,...) error(string.format(format,...),0) end})
        -- factory executes the actual tail; its expected raise is observed by
        -- the surrounding core provider pcall. It never starts a process.
        return tail
    end

    function persistence.check(ctx,work,cases)
        assert(type(cases)=="table" and #cases>=4,"Reporter persistence cases missing")
        local actual_core=assert(io.readfile(path.join(ctx.root,"tools/pipeline/core/launch.lua"),{encoding="binary"}))
        local actual_supervisor=assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/launch/live_roles.lua"),{encoding="binary"}))
        local data=import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
        local json=import("core.base.json",{anonymous=true})
        local status=import("tools.pipeline.domains.launch.status",{rootdir=ctx.root,anonymous=true})
        local reason=import("tools.pipeline.domains.launch.reason",{rootdir=ctx.root,anonymous=true})
        local seed_case
        for _,row in ipairs(cases) do
            if row.expectedPredicate=="full-retirement-tuple" and row.cleanupFailure then seed_case=row;break end
        end
        assert(seed_case,"Seeded-primary control requires the actual tuple and secondary cleanup")
        for _,prior in ipairs({
            {reason="original Full peer retirement missing",code="original-full-peer-retirement-missing"},
            {reason="Earlier fixture failure",code="unclassified"}
        }) do
            cases[#cases+1]={invoke=seed_case.invoke,expectedCode=prior.code,cleanupFailure=true,
                priorPrimary={phase="await-provider-first-client",reason=prior.reason}}
        end
        for index,row in ipairs(cases) do
            assert(not ctx.cancelled(),"Full persistence controls cancelled")
            assert(type(row.invoke)=="function" and type(row.expectedCode)=="string")
            local root=path.join(work,"persist-"..index)
            assert(not os.exists(root) and not os.islink(root),"Persistence work must be fresh")
            local sentinel=path.join(root,"tools/pipeline/domains/launch/session.lua")
            os.mkdir(path.directory(sentinel));io.writefile(sentinel,"-- inert provider identity only\n")
            local current={root=root,command="live-session",host=ctx.host,target=ctx.host,
                host_arch=ctx.host_arch,target_arch=ctx.host_arch,args={},inputs={},cancelled=function() return false end}
            local captured, reached
            local imports={
                command_options={check_live=function() end},data=data,
                ["lib.lua.pcall"]=pcall,
                ["tools.pipeline.core.platform"]={resolve=function()
                    return {can_execute=true,host_arch=ctx.host_arch,target_arch=ctx.host_arch}
                end},
                ["tools.pipeline.domains.launch.status"]=status,
                ["tools.pipeline.domains.launch.reason"]=reason,
                ["tools.pipeline.domains.launch.outcome"]={accepted=function() error("failed provider was accepted",0) end},
                ["tools.pipeline.domains.launch.session"]={run=function(routed)
                    assert(routed==current and type(routed.launch_record)=="table")
                    local record=routed.launch_record
                    record.phase="fixture-full-retirement";record.mode="Full"
                    if row.priorPrimary then
                        assert(routed.launch_failure==nil and record.failureCode==nil and record.providerFailure==nil)
                        record.primaryFailure=row.priorPrimary
                    end
                    local ok,cause=pcall(row.invoke,routed)
                    assert(not ok,"Actual failing reporter case did not fail")
                    assert(routed.fixture_full_caller_invoked and routed.fixture_full_retirement_invoked and
                        routed.fixture_full_callback_invoked and routed.fixture_full_reporter,
                        "Actual Full retirement was not reached after setup")
                    reached=true
                    if row.priorPrimary then
                        local fixture=routed.fixture_full_reporter
                        assert(record.primaryFailure==row.priorPrimary and record.failureCode==nil and
                            record.providerFailure==nil and fixture.clock_reads==1 and fixture.projections==0 and
                            fixture.digests==0,"Full reporter overwrote an earlier primary-only failure")
                    else
                        captured=assert(record.providerFailure,"Actual provider object missing before supervisor")
                        assert(record.failureCode==row.expectedCode and captured.predicate==row.expectedPredicate)
                    end
                    return supervisor_tail(ctx,routed,actual_supervisor,record,cause,row.cleanupFailure)
                end},
            }
            local fake_os={scriptdir=function() return "fixture-only" end,getenv=function() return nil end,
                islink=os.islink,isdir=os.isdir,mkdir=os.mkdir,exists=os.exists,isfile=os.isfile}
            local core=factory("local run,write_manifest\n"..actual_core,
                {"import","os","assert","ipairs","type","path","hash","table","raise"},
                "return {run=run,write_manifest=write_manifest}",
                {import=function(name) return assert(imports[name],"Unexpected core import "..name) end,
                 os=fake_os,assert=assert,ipairs=ipairs,type=type,path=path,hash=hash,table=table,
                 raise=function(format,...) error(string.format(format,...),0) end})
            local ok=pcall(core.run,current)
            assert(not ok and reached,"Failed Full provider did not reach the actual receiver")
            local manifest_file=path.join(current.work_dir,"launcher.json")
            local receipt_file=path.join(current.work_dir,"result.json")
            local manifest=data.read(manifest_file)
            local receipt=data.read(receipt_file)
            assert(manifest.failureCode==row.expectedCode and manifest.result=="fail")
            if row.priorPrimary then
                assert(current.launch_record.primaryFailure==row.priorPrimary and
                    same(manifest.primaryFailure,row.priorPrimary) and manifest.providerFailure==nil and
                    type(receipt.error)=="string" and receipt.error:sub(1,#row.priorPrimary.reason)==row.priorPrimary.reason,
                    "Later Full failure replaced an earlier primary-only failure")
            else
                assert(manifest.providerFailure.predicate==row.expectedPredicate and captured==current.launch_record.providerFailure)
                assert(same(manifest.providerFailure,captured),"Saved first provider object differs")
                assert(manifest.primaryFailure and manifest.primaryFailure.phase=="fixture-full-retirement")
                assert(same(manifest.providerFailure.clock,captured.clock) and
                    manifest.providerFailure.clock.failureObservedMs==captured.clock.failureObservedMs,
                    "Projection rewrote observation clock")
            end
            if row.cleanupFailure then
                assert(manifest.released==false and type(receipt.error)=="string" and
                    receipt.error:find("Worker cleanup incomplete",1,true) and manifest.providerCleanup and
                    manifest.providerCleanup.release=="unconfirmed" and manifest.providerCleanup.unresolved["full-data"]==true,
                    "Later cleanup failure was not retained separately")
            end
            assert(receipt.result=="fail" and receipt.exitCode==1 and receipt.launcher=="launcher.json")
            assert(receipt.launcherSha256==hash.sha256(manifest_file):upper(),"Saved manifest digest link differs")
            if row.verify then row.verify(manifest,receipt,captured) end
        end
        return true
    end
end

function check(ctx,work)
    assert(not ctx.cancelled(),"Full failure controls cancelled")
    local sources={
        full=assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/daybreak/full.lua"),{encoding="binary"})),
        launcher=assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/daybreak/launch.lua"),{encoding="binary"}))
    }
    assert(callee.check(ctx,path.join(work,"callee"),sources))
    assert(reporter.check(ctx,path.join(work,"reporter"),sources.launcher))
    assert(dispatch.check(ctx,path.join(work,"dispatch"),sources))
    assert(persistence.check(ctx,path.join(work,"persistence"),reporter.persistence_cases(ctx,sources.launcher)))
    assert(not ctx.cancelled(),"Full failure controls cancelled")
    return true
end
