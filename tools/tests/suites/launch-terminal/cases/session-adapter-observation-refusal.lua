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

-- Compile the actual production callback with inert dependencies. This keeps
-- its guards and operation order in the test instead of copying their logic.
local function paired_release_history(ctx)
    local source = assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/daybreak/launch.lua"),
                                     {encoding="binary"}),"Missing original paired provider")
    local first = assert(source:find("    function provider.connect_ready(role)",1,true),
                         "Missing original paired connection callback")
    local after = assert(source:find("    local function wait_signal(",first,true),
                         "Missing original paired connection boundary")
    local budget_first=assert(source:find("    local function budget()",1,true),"Missing original provider budget")
    local budget_after=assert(source:find("    -- Cached original observations",budget_first,true),
                              "Missing original provider budget boundary")
    -- deserialize retains an empty global environment. Bind only the actual
    -- builtins used by this production body and its original budget closure.
    local names = {"assert","type","table","provider","paired","paired_owner","scan","records","requests","deadline",
                   "original_launch_attempt","phases","ctx","input","pins","ordinary","images",
                   "os","io","e","core","label","run","observed_actor","observed_host",
                   "connection","hash","cutoff_observed"}
    local bindings = {}
    for _,name in ipairs(names) do table.insert(bindings,"local " .. name .. "=env." .. name) end
    local factory = assert(("function(env)\n" .. table.concat(bindings,"\n") .. "\n" ..
        source:sub(budget_first,budget_after-1) .. source:sub(first,after-1) ..
        "\nreturn provider.connect_ready\nend"):deserialize(),
        "Original paired callback did not compile")
    local pcall = import("lib.lua.pcall",{anonymous=true})
    local stages = {"initial-readiness-check","original-attempt-and-window","current-input-verification","fresh-issuance",
                    "fresh-ticket-verification","marker-publication"}
    local boundary_stages = {"current-input-verification","fresh-issuance","fresh-ticket-verification","marker-publication"}

    local function fixture(mode,bounds)
        bounds=bounds or {}
        local state = {record={},calls={},clock=10000,scans=0,checks=0,reads=0,digests=0,cutoffs=0,
                       scoped=0,scopeReturns=0,scopeThrows=0,scopeActions=0,scopeCloses=0,scopeActive=false,
                       scopes={},scopeOrder={},aExit=bounds.aExit or 200,cutoff=bounds.cutoff or 800}
        local active_role
        local function event(name) table.insert(state.calls,name) end
        local records = {Host={latest_tick=10},A={identity=31,pid=41,directory="A",native_capture="capture-A"},
                         B={identity=32,pid=42,directory="B",native_capture="capture-B"}}
        local requests = {A={ticket="ticket-A",launched={}},B={ticket="ticket-B",launched={}}}
        local pins = {PrivateHelperSha256=string.rep("A",64),
                      RoleBuildSha256={client=string.rep("B",64),server=string.rep("C",64)},
                      ArtifactSha256={client=string.rep("D",64)}}
        local provider = {ops={check=function() state.checks=state.checks+1 end},
                          plan={AnchorTick=100,Signals={["a-exit"]={Tick=state.aExit},["b-first-join"]={ByTick=state.cutoff}}}}
        local env = {assert=assert,type=type,table={insert=table.insert},
            provider=provider,paired=true,records=records,requests=requests,pins=pins,
            phases={["a-exit"]={process=records.A.identity,tick=state.aExit}},
            ctx={launch_record=state.record,cancelled=function() return state.cancelled==true end},deadline=100000,
            images={client="inert-client"},label="inert-paired-history",run=17,
            scan=function() state.scans=state.scans+1 end,
            ordinary=function(file) assert(file=="inert-client.build.json");return file end,
            os={mclock=function() state.clock=state.clock+1;return state.clock end,
                isfile=function(file) return file=="inert-client.build.json" end},
            io={readfile=function(file)
                assert(file=="inert-client.build.json","Unexpected paired fixture read")
                state.reads=state.reads+1;return "inert-receipt"
            end},
            e={files={digest=function(raw)
                assert(raw=="inert-receipt");state.digests=state.digests+1;return pins.RoleBuildSha256.client
            end}},
            core={array=function(value) return value or {} end,
                  decode=function(raw) assert(raw=="inert-receipt");return {program=pins.ArtifactSha256.client} end},
            hash={sha256=function() raise("Unexpected paired fixture hash") end},
            observed_actor=function(role) return {role=role} end,
            observed_host=function() return {tick=records.Host.latest_tick} end,
            original_launch_attempt=function(role,attempt,pid,directory,capture,replacement)
                assert(state.scopeActive,"Original paired checks escaped their connection scope")
                active_role=role
                assert(attempt==1 and pid==records[role].pid and directory==role and
                       capture=="capture-"..role and replacement==false,"Changed paired original attempt")
            end,
            cutoff_observed=function(name,role,cutoff,comparison)
                assert(name=="paired-connect-B" and role=="B" and cutoff==state.cutoff and
                       comparison=="exclusive release window reached","Changed original cutoff")
                state.cutoffs=state.cutoffs+1
            end}
        env.input={mode="EarlyMovement",verify=function(selected)
            assert(selected==true);event("verify-"..active_role)
            if mode=="verify-throws" then raise("inert current verification failed") end
            return {sha256=pins.PrivateHelperSha256,client=pins.RoleBuildSha256.client,server=pins.RoleBuildSha256.server}
        end}
        env.paired_owner={before_issue=function(role) event("before-"..role) end,
                          release=function(role)
                              assert(state.scopeActive,"Paired publication escaped its connection scope")
                              event("release-"..role)
                              if state.markerReturn~=nil then return state.markerReturn end
                              return true
                          end}
        env.connection={issue=function(role,attempt)
            assert(attempt==1);event("issue-"..role)
            if role=="B" then
                state.issueBoundary=state.record.daybreakConnectRelease
                state.scansAtIssue=state.scans
                state.checksAtIssue=state.checks
                if bounds.afterIssue~=nil then records.Host.latest_tick=bounds.afterIssue
                elseif mode=="B-cutoff" then records.Host.latest_tick=state.cutoff end
                if mode=="cancel-after-B-issue" then state.cancelled=true end
            end
            return requests[role].ticket,"evidence-"..role
        end,verify=function(ticket)
            assert(ticket==requests[active_role].ticket);event("ticket-"..active_role)
        end,with_paired_connection=function(role,action)
            assert((role=="A" or role=="B") and type(action)=="function" and not state.scopeActive,
                   "Wrong original paired connection scope")
            assert(state.scopes[role]==nil,"Repeated inert original role scope")
            local scope={actions=0,closes=0,returns=0,throws=0}
            state.scopes[role]=scope
            local function scope_event(name) table.insert(state.scopeOrder,name.."-"..role) end
            scope_event("enter")
            state.scoped=state.scoped+1;state.scopeActive=true
            -- Model only the public holder callback contract, not native
            -- acquisition, ownership, binding or cleanup implementation.
            local owned=false
            local ok,result=pcall(function()
                if mode=="scope-acquisition-refused" then raise("inert holder acquisition failed") end
                owned=true;state.scopeActions=state.scopeActions+1;scope.actions=scope.actions+1;scope_event("action")
                local released=action()
                assert(released==true,"paired connection sequence did not complete")
                return released
            end)
            local closed=true
            if owned then
                state.scopeCloses=state.scopeCloses+1
                scope.closes=scope.closes+1;scope_event("close")
                closed=mode~="scope-close-refused"
            end
            state.scopeActive=false
            if not ok then
                state.primaryError=result;state.scopeThrows=state.scopeThrows+1;scope.throws=scope.throws+1;scope_event("throw")
                raise("%s",result)
            end
            if not closed then
                state.scopeThrows=state.scopeThrows+1;scope.throws=scope.throws+1;scope_event("throw")
                raise("inert owned holder close failed")
            end
            state.scopeReturns=state.scopeReturns+1
            scope.returns=scope.returns+1;scope_event("return")
            return result
        end}
        state.connect=factory(env)
        state.records,state.requests=records,requests
        return state
    end

    local function history(state,role,kind)
        local found={}
        for index,row in ipairs(assert(state.record.daybreakPairedReleaseHistory,"Missing original release history")) do
            assert(row.clock=="xmake-os.mclock-ms" and (row.role=="A" or row.role=="B"),
                   "Unbound paired release history")
            assert(row.ordinal==index and row.attempt==1 and row.runId=="inert-paired-history" and
                   row.run==17 and row.session==17,"Wrong original release-history identity")
            local callback=state.record.daybreakPairedReleaseHistory[row.callOrdinal]
            assert(callback and callback.kind=="callback" and callback.role==row.role and
                   callback.ordinal<=row.ordinal and callback.callOrdinal==callback.ordinal,
                   "Paired history lost its original callback")
            if row.role==role and row.kind==kind then table.insert(found,row) end
        end
        return found
    end
    local function complete_operations(state,role)
        local operations=history(state,role,"operation")
        assert(#operations==6,"Missing or repeated original paired operation")
        for index,row in ipairs(operations) do
            assert(row.stage==stages[index] and row.status=="returned" and
                   type(row.enteredMs)=="number" and row.returnedMs>=row.enteredMs and
                   row.elapsedMs==row.returnedMs-row.enteredMs,"Wrong original operation timing")
        end
        local boundaries=history(state,role,"boundary")
        assert(#boundaries==4,"Missing or repeated original release boundary")
        for index,row in ipairs(boundaries) do
            assert(row.stage==boundary_stages[index] and row.status=="returned" and type(row.hostTick)=="number" and
                   row.cutoff==(role=="A" and 100 or state.cutoff),"Wrong original release boundary")
        end
        local callbacks=history(state,role,"callback")
        assert(#callbacks==1 and callbacks[1].stage=="connect-ready" and callbacks[1].status=="returned" and
               callbacks[1].elapsedMs==callbacks[1].returnedMs-callbacks[1].enteredMs,
               "Missing original callback timing")
    end
    local function original_a_history(state)
        local prefix={}
        for index,row in ipairs(state.record.daybreakPairedReleaseHistory) do
            assert(row.role=="A","Expected original A-only history")
            local values={}
            for key,value in pairs(row) do values[key]=value end
            prefix[index]={row=row,values=values}
        end
        return prefix
    end
    local function unchanged_a_history(state,prefix)
        for index,original in ipairs(prefix) do
            local row=state.record.daybreakPairedReleaseHistory[index]
            assert(row==original.row,"Later B boundary replaced original A history")
            for key,value in pairs(original.values) do
                assert(row[key]==value,"Later B boundary changed original A history value")
            end
            for key,value in pairs(row) do
                assert(original.values[key]==value,"Later B boundary added original A history value")
            end
        end
        complete_operations(state,"A")
    end
    local function scoped_outcome(state,role,returns,throws)
        local scope=assert(state.scopes[role],"Missing inert original role scope")
        assert(scope.actions==1 and scope.closes==1 and scope.returns==returns and scope.throws==throws,
               "Wrong original per-role holder outcome")
        local order={}
        for _,entry in ipairs(state.scopeOrder) do
            if entry:sub(-2)=="-"..role then table.insert(order,entry) end
        end
        assert(table.concat(order,",")=="enter-"..role..",action-"..role..",close-"..role..","..
               (returns==1 and "return-" or "throw-")..role,"Holder close did not precede original scope outcome")
    end

    local kept=fixture("kept")
    assert(kept.connect("A")==true)
    complete_operations(kept,"A")
    local prefix=original_a_history(kept)
    kept.records.Host.latest_tick=200
    assert(kept.connect("B")==true)
    complete_operations(kept,"A");complete_operations(kept,"B")
    unchanged_a_history(kept,prefix)
    scoped_outcome(kept,"A",1,0);scoped_outcome(kept,"B",1,0)
    assert(table.concat(kept.calls,",")=="before-A,verify-A,issue-A,ticket-A,release-A,before-B,verify-B,issue-B,ticket-B,release-B" and
           kept.scans==10 and kept.reads==2 and kept.digests==2 and kept.cutoffs==0 and
           kept.scoped==2 and kept.scopeActions==2 and kept.scopeCloses==2 and kept.scopeReturns==2 and kept.scopeThrows==0 and not kept.scopeActive and
           kept.requests.A.issuedEvidenceId=="evidence-A" and kept.records.A.issuedEvidenceId=="evidence-A" and
           kept.requests.B.issuedEvidenceId=="evidence-B" and kept.records.B.issuedEvidenceId=="evidence-B",
           "Paired instrumentation repeated or changed an original operation")

    local refused=fixture("B-cutoff")
    assert(refused.connect("A")==true)
    complete_operations(refused,"A")
    local original_a=original_a_history(refused)
    refused.records.Host.latest_tick=200
    local ok,reason=pcall(refused.connect,"B")
    assert(not ok and tostring(reason):find("paired original release window expired",1,true),
           "Original B cutoff did not refuse")
    assert(table.concat(refused.calls,",")=="before-A,verify-A,issue-A,ticket-A,release-A,before-B,verify-B,issue-B" and
           refused.scans==9 and refused.reads==2 and refused.digests==2 and refused.cutoffs==1 and
           refused.scoped==2 and refused.scopeActions==2 and refused.scopeCloses==2 and refused.scopeReturns==1 and refused.scopeThrows==1 and not refused.scopeActive and
           refused.requests.B.issuedEvidenceId==nil and refused.records.B.issuedEvidenceId==nil,
           "Cutoff reached ticket verification or B publication")
    unchanged_a_history(refused,original_a)
    scoped_outcome(refused,"A",1,0);scoped_outcome(refused,"B",0,1)
    local boundaries=history(refused,"B","boundary")
    assert(#boundaries==3 and boundaries[3].stage=="fresh-ticket-verification" and
           boundaries[3].hostTick==800 and boundaries[3].cutoff==800 and boundaries[3].status=="entered" and
           boundaries[3].returnedMs==nil and boundaries[3].elapsedMs==nil,
           "Failed cutoff lost its original boundary or fabricated a return")
    local operations=history(refused,"B","operation")
    assert(#operations==4 and operations[1].status=="returned" and operations[2].status=="returned" and
           operations[3].status=="returned" and operations[4].status=="returned" and
           operations[4].stage=="fresh-issuance",
           "Cutoff fabricated a later operation")
    assert(refused.record.daybreakConnectRelease.role=="B" and
           refused.record.daybreakConnectRelease.stage=="fresh-ticket-verification" and
           refused.record.daybreakConnectRelease.status=="entered" and
           refused.record.daybreakConnectRelease.hostTick==800 and refused.record.daybreakConnectRelease.cutoff==800,
           "Original latest-boundary compatibility fields changed")
    local callbacks=history(refused,"B","callback")
    assert(#callbacks==1 and callbacks[1].status=="entered" and callbacks[1].returnedMs==nil and
           callbacks[1].elapsedMs==nil,"Cutoff fabricated callback return")

    -- Original-shaped A exit/window and exact post-Issue samples. These are
    -- inert replays of the boundary values, not reconstructed live results.
    for _,sample in ipairs({3489,3490,3710}) do
        local original=fixture("original-B-window",{aExit=2890,cutoff=3490,afterIssue=sample})
        assert(original.connect("A")==true)
        local a_history=original_a_history(original)
        original.records.Host.latest_tick=2890
        local returned,problem=pcall(original.connect,"B")
        unchanged_a_history(original,a_history)
        scoped_outcome(original,"A",1,0)
        local guards=history(original,"B","boundary")
        if sample==3489 then
            assert(returned and problem==true,"Cutoff-minus-one original-shaped sample refused")
            complete_operations(original,"B");scoped_outcome(original,"B",1,0)
            assert(guards[3].hostTick==sample and guards[4].hostTick==sample and original.cutoffs==0 and
                   original.requests.B.issuedEvidenceId=="evidence-B" and original.records.B.issuedEvidenceId=="evidence-B" and
                   table.concat(original.calls,",")=="before-A,verify-A,issue-A,ticket-A,release-A,before-B,verify-B,issue-B,ticket-B,release-B",
                   "Cutoff-minus-one changed effect order or original B evidence output")
        else
            assert(not returned and tostring(problem):find("paired original release window expired",1,true),
                   "Equality or original overrun did not reach the strict cutoff refusal")
            scoped_outcome(original,"B",0,1)
            local phases=history(original,"B","operation")
            local callback=history(original,"B","callback")[1]
            assert(#guards==3 and guards[3].stage=="fresh-ticket-verification" and guards[3].status=="entered" and
                   guards[3].hostTick==sample and guards[3].cutoff==3490 and guards[3].returnedMs==nil and
                   guards[3].elapsedMs==nil and #phases==4 and phases[4].stage=="fresh-issuance" and
                   phases[4].status=="returned" and callback.status=="entered" and callback.returnedMs==nil and
                   callback.elapsedMs==nil and original.cutoffs==1 and
                   original.requests.B.issuedEvidenceId==nil and original.records.B.issuedEvidenceId==nil and
                   original.record.daybreakConnectRelease.stage=="fresh-ticket-verification" and
                   original.record.daybreakConnectRelease.hostTick==sample and original.record.daybreakConnectRelease.cutoff==3490 and
                   table.concat(original.calls,",")=="before-A,verify-A,issue-A,ticket-A,release-A,before-B,verify-B,issue-B",
                   "Original cutoff fabricated later work, evidence IDs or a returned boundary")
        end
        assert(original.scopeCloses==2 and original.scoped==2 and not original.scopeActive,
               "Original-shaped row did not attempt exactly one close per role")
    end

    local cancelled=fixture("cancel-after-B-issue",{aExit=2890,cutoff=3490,afterIssue=3489})
    assert(cancelled.connect("A")==true)
    local cancelled_a=original_a_history(cancelled)
    cancelled.records.Host.latest_tick=2890
    local returned,problem=pcall(cancelled.connect,"B")
    assert(not returned and tostring(problem):find("original session cancelled or deadline elapsed",1,true) and
           tostring(cancelled.primaryError):find("original session cancelled or deadline elapsed",1,true),
           "Actual cancellation budget did not preserve the primary refusal")
    unchanged_a_history(cancelled,cancelled_a)
    scoped_outcome(cancelled,"A",1,0);scoped_outcome(cancelled,"B",0,1)
    local guards=history(cancelled,"B","boundary")
    local callback=history(cancelled,"B","callback")[1]
    operations=history(cancelled,"B","operation")
    assert(#guards==3 and guards[3].stage=="fresh-ticket-verification" and guards[3].status=="entered" and
           guards[3].hostTick==nil and guards[3].cutoff==nil and guards[3].returnedMs==nil and guards[3].elapsedMs==nil and
           #operations==4 and operations[4].stage=="fresh-issuance" and operations[4].status=="returned" and
           callback.status=="entered" and callback.returnedMs==nil and callback.elapsedMs==nil and
           cancelled.scans==cancelled.scansAtIssue and cancelled.checks==cancelled.checksAtIssue and
           cancelled.cutoffs==0 and cancelled.scopeCloses==2 and
           cancelled.requests.B.issuedEvidenceId==nil and cancelled.records.B.issuedEvidenceId==nil and
           cancelled.record.daybreakConnectRelease==cancelled.issueBoundary and
           cancelled.record.daybreakConnectRelease.stage=="fresh-issuance" and
           cancelled.record.daybreakConnectRelease.hostTick==2890 and cancelled.record.daybreakConnectRelease.cutoff==3490 and
           table.concat(cancelled.calls,",")=="before-A,verify-A,issue-A,ticket-A,release-A,before-B,verify-B,issue-B",
           "Cancellation fabricated a fresh cutoff sample, later effect or latest-boundary replacement")

    local before=fixture("cancel-before-B-acquisition",{aExit=2890,cutoff=3490,afterIssue=3489})
    assert(before.connect("A")==true)
    local before_a=original_a_history(before)
    local previous_boundary,previous_scans,previous_checks=before.record.daybreakConnectRelease,before.scans,before.checks
    before.records.Host.latest_tick=2890;before.cancelled=true
    returned,problem=pcall(before.connect,"B")
    assert(not returned and tostring(problem):find("original session cancelled or deadline elapsed",1,true),
           "Original initial budget allowed cancelled B acquisition")
    unchanged_a_history(before,before_a)
    scoped_outcome(before,"A",1,0)
    operations=history(before,"B","operation")
    callback=history(before,"B","callback")[1]
    assert(#operations==1 and operations[1].stage=="initial-readiness-check" and operations[1].status=="entered" and
           operations[1].returnedMs==nil and operations[1].elapsedMs==nil and callback.status=="entered" and
           callback.returnedMs==nil and callback.elapsedMs==nil and #history(before,"B","boundary")==0 and
           before.scopes.B==nil and before.scoped==1 and before.scopeActions==1 and before.scopeCloses==1 and
           before.scopeReturns==1 and before.scans==previous_scans and before.checks==previous_checks and before.cutoffs==0 and
           before.requests.B.issuedEvidenceId==nil and before.records.B.issuedEvidenceId==nil and
           before.record.daybreakConnectRelease==previous_boundary and
           table.concat(before.calls,",")=="before-A,verify-A,issue-A,ticket-A,release-A",
           "Initial cancellation entered a B holder/action/scan or rewrote original A history")

    local failed=fixture("verify-throws")
    ok,reason=pcall(failed.connect,"A")
    assert(not ok and tostring(reason):find("inert current verification failed",1,true),
           "Original current verification exception changed")
    operations=history(failed,"A","operation")
    assert(#operations==3 and operations[1].stage=="initial-readiness-check" and operations[1].status=="returned" and
           operations[2].stage=="original-attempt-and-window" and operations[2].status=="returned" and
           operations[3].stage=="current-input-verification" and operations[3].status=="entered" and
           operations[3].returnedMs==nil and operations[3].elapsedMs==nil and
           table.concat(failed.calls,",")=="before-A,verify-A" and failed.scans==2 and
           failed.scoped==1 and failed.scopeActions==1 and failed.scopeCloses==1 and failed.scopeReturns==0 and failed.scopeThrows==1 and not failed.scopeActive and
           failed.reads==0 and failed.digests==0,"Thrown verification fabricated return or later work")
    callbacks=history(failed,"A","callback")
    assert(#callbacks==1 and callbacks[1].status=="entered" and callbacks[1].returnedMs==nil and
           callbacks[1].elapsedMs==nil,"Thrown verification fabricated callback return")
    scoped_outcome(failed,"A",0,1)

    local function incomplete_callback(state)
        local callbacks=history(state,"A","callback")
        assert(#callbacks==1 and callbacks[1].status=="entered" and callbacks[1].returnedMs==nil and
               callbacks[1].elapsedMs==nil and state.scoped==1 and state.scopeReturns==0 and
               state.scopeThrows==1 and not state.scopeActive,"Rejected holder scope fabricated callback completion")
    end
    for _,nontrue in ipairs({false,{original=true}}) do
        local rejected=fixture("nontrue-marker-result")
        rejected.markerReturn=nontrue
        ok,reason=pcall(rejected.connect,"A")
        assert(not ok and tostring(reason):find("paired connection sequence did not complete",1,true),
               "Nontrue original sequence gained a successful holder result")
        incomplete_callback(rejected)
        operations=history(rejected,"A","operation")
        assert(#operations==6 and operations[6].stage=="marker-publication" and operations[6].status=="returned" and
               rejected.scopeActions==1 and rejected.scopeCloses==1,
               "Rejected sequence lost the actual returned marker operation or repeated the scope")
    end
    local acquisition=fixture("scope-acquisition-refused")
    ok,reason=pcall(acquisition.connect,"A")
    assert(not ok and tostring(reason):find("inert holder acquisition failed",1,true),"Acquisition refusal changed")
    incomplete_callback(acquisition)
    operations=history(acquisition,"A","operation")
    assert(#operations==1 and operations[1].stage=="initial-readiness-check" and operations[1].status=="returned" and
           acquisition.scopeActions==0 and acquisition.scopeCloses==0 and acquisition.scans==1 and
           acquisition.reads==0 and acquisition.digests==0 and #acquisition.calls==0,
           "Refused acquisition entered the original release sequence")
    local closing=fixture("scope-close-refused")
    ok,reason=pcall(closing.connect,"A")
    assert(not ok and tostring(reason):find("inert owned holder close failed",1,true),"Closing refusal changed")
    incomplete_callback(closing)
    operations=history(closing,"A","operation")
    assert(#operations==6 and operations[6].stage=="marker-publication" and operations[6].status=="returned" and
           closing.scopeActions==1 and closing.scopeCloses==1,
           "Closing refusal fabricated callback success or lost the completed inner sequence")
end

-- Read the real public nomination gate with an inert inherited environment.
-- No process environment is changed by these controls.
local function paired_nomination_contract(ctx)
    local source=assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/launch/live_roles.lua"),
                                   {encoding="binary"}),"Missing original paired environment gate")
    local first=assert(source:find("    local function check_paired_env(",1,true),"Missing original nomination gate")
    local after=assert(source:find("    local function start(role,attempt,channel)",first,true),
                       "Missing original nomination boundary")
    local factory=assert(("function(env)\nlocal assert,pairs=env.assert,env.pairs\n" ..
        "local ctx,paired,hostless,os=env.ctx,env.paired,env.hostless,env.os\n" ..
        source:sub(first,after-1) .. "\nreturn check_paired_env\nend"):deserialize(),
        "Original paired nomination gate did not compile")
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local function gate(paired,hostless,inherited)
        return factory({assert=assert,pairs=pairs,ctx={host="windows"},paired=paired,hostless=hostless,
                        os={getenv=function(key) assert(key=="WRECKSHOP_PAIRED_READY");return inherited end}})
    end
    local paired=gate(true,false)
    paired("A",1,{WRECKSHOP_PAIRED_READY="EarlyMovement:A"})
    paired("B",1,{WRECKSHOP_PAIRED_READY="EarlyMovement:B"})
    paired("Host",1,{})
    paired("A",2,{})
    local function refused(check,role,attempt,env,message)
        local ok,reason=pcall(check,role,attempt,env)
        assert(not ok and tostring(reason):find(message,1,true),"Expected original nomination refusal: "..message)
    end
    for _,value in ipairs({"A","B","Full:A","PendingConnection:A","EarlyMovement:B","EarlyMovement:A:2"}) do
        refused(paired,"A",1,{WRECKSHOP_PAIRED_READY=value},"Unexpected paired readiness selector")
    end
    refused(paired,"B",2,{WRECKSHOP_PAIRED_READY="EarlyMovement:B"},"Unexpected paired readiness selector")
    refused(paired,"Host",1,{WRECKSHOP_PAIRED_READY="EarlyMovement:A"},"Unexpected paired readiness selector")
    refused(paired,"A",1,{wreckshop_paired_ready="EarlyMovement:A"},"Ambiguous paired readiness selector")
    refused(gate(true,false,"EarlyMovement:A"),"A",1,{WRECKSHOP_PAIRED_READY="EarlyMovement:A"},
            "Paired readiness requires an original request environment")
    local hostless=gate(false,true)
    hostless("A",1,{WRECKSHOP_PAIRED_READY="A"})
    hostless("B",1,{})
    refused(hostless,"A",1,{WRECKSHOP_PAIRED_READY="EarlyMovement:A"},"Unexpected paired readiness selector")
    refused(hostless,"A",2,{WRECKSHOP_PAIRED_READY="A"},"Unexpected paired readiness selector")
    refused(gate(false,false),"A",1,{WRECKSHOP_PAIRED_READY="EarlyMovement:A"},"Unexpected paired readiness selector")
end

-- Read the producer's real role environment block. Probe the offer without
-- allocating directories or starting a client process.
local function protocol_frame_request_contract(ctx)
    local source = assert(io.readfile(path.join(ctx.root, "tools/pipeline/domains/daybreak/launch.lua"),
                                     {encoding="binary"}), "Missing original frame request producer")
    local start = "            env.WRECKSHOP_CLIENT_QUIT_FILE=quit\n            if not steady then\n"
    local finish = "            -- Only the original A may inherit the explicit PF1 diagnostic control."
    local first = assert(source:find(start, 1, true), "Missing original client frame request start")
    local after = assert(source:find(finish, first, true), "Missing original client frame request end")
    assert(not source:find(start, first + #start, true) and not source:find(finish, after + #finish, true),
           "Ambiguous original client frame request block")
    local request = assert(("function(env, quit, steady, input, role, frame_root, path, os, assert, " ..
        "trace, run, captures, tostring)\n" .. source:sub(first, after - 1) .. "\nend"):deserialize(),
        "Original client frame request did not compile")
    local frame_root = path.join(ctx.work_dir, "inert-protocol-frames")
    local quit = path.join(ctx.work_dir, "inert-protocol.quit")
    local run = 100
    local captures = {A=102, B=103, Incompatible=107}
    local function check(mode, role, steady, want_frames)
        local env, checked, created = {}, {}, {}
        local expected = path.join(frame_root, role)
        local trace = path.join(ctx.work_dir, role .. ".trace.jsonl")
        local files = {
            exists = function(file) checked[#checked + 1] = file; return false end,
            mkdir = function(file) created[#created + 1] = file end
        }
        request(env, quit, steady, {mode=mode}, role, frame_root, path, files, assert,
                trace, run, captures, tostring)
        assert(env.WRECKSHOP_CLIENT_QUIT_FILE == quit and env.WRECKSHOP_CLIENT_CAPTURE == trace and
               env.WRECKSHOP_CAPTURE_RUN_ID == "100" and env.WRECKSHOP_CAPTURE_SESSION_ID == "100" and
               env.WRECKSHOP_CAPTURE_PROCESS_ID == tostring(captures[role]),
               "Frame request changed original client capture identity")
        assert(env.WRECKSHOP_PRESENTATION_TRACE == (not steady and "1" or nil),
               "Frame request changed presentation trace selection")
        if want_frames then
            assert(env.WRECKSHOP_FRAME_DIR == expected and #checked == 1 and checked[1] == expected and
                   #created == 1 and created[1] == expected, "Original client PNG request missing")
        else
            assert(env.WRECKSHOP_FRAME_DIR == nil and #checked == 0 and #created == 0,
                   "An unsupported client PNG destination was offered")
        end
    end
    check("Protocol", "Incompatible", false, false)
    check("Protocol", "A", false, true)
    check("Protocol", "B", false, true)
    check("EarlyMovement", "A", false, true)
    check("Steady", "A", true, false)
end

-- Exercise the actual provider drain callsite with the real pure release
-- checker. The accounting/lifecycle rows below are inert originals, not a
-- native process observation or acceptance of an interrupted collection.
local function provider_worker_drain(ctx)
    local source=assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/daybreak/launch.lua"),
                                   {encoding="binary"}),"Missing original worker drain provider")
    local first=assert(source:find("    function provider.drain_workers()",1,true),"Missing original provider drain")
    local after=assert(source:find("    function provider.release()",first,true),"Missing original provider release boundary")
    local names={"assert","pairs","provider","connection","records","verified","input","worker_starts","worker_stops",
                 "full_module","obs","worker_completion","ctx"}
    local bindings={"local workers_drained=false"}
    for _,name in ipairs(names) do table.insert(bindings,"local "..name.."=env."..name) end
    local factory=assert(("function(env)\n"..table.concat(bindings,"\n").."\n"..source:sub(first,after-1)..
        "\nreturn provider.drain_workers,function() return workers_drained,verified end\nend"):deserialize(),
        "Original provider drain did not compile")
    local worker=import("tools.pipeline.domains.daybreak.worker_completion",{rootdir=ctx.root,anonymous=true})
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local function fixture(mode,verified,host_present,clean)
        local state={closedCalls=0,checkCalls=0,predicateCalls=0,record={result="fail",released=false}}
        state.primary={reason="connect-ready-B"};state.record.primaryFailure=state.primary
        local ready={kind="workerReady",workerPid=20,incarnation=1,sequence=3,originalRef="authority#4"}
        local stop=clean and {kind="workerShutdown",workerPid=20,incarnation=1,sequence=4,
                             clean=true,originalRef="authority#5"} or nil
        local starts={["20/1"]=ready}
        local stops=stop and {["20/1"]=stop} or {}
        local accounting={accounting_complete=true,started=29,remaining={"conhost","host","worker"},
                          held=true,cancelled=true,code=1,post_stop_job_empty=true,cleanup_failed=false}
        local env={assert=assert,pairs=pairs,provider={},records=host_present and {Host={identity=7}} or {},verified=verified,
            input={mode=mode},worker_starts=starts,worker_stops=stops,obs={},ctx={launch_record=state.record}}
        env.connection={closed_roles=function(role,disposition)
            state.closedCalls=state.closedCalls+1
            assert(role==nil and disposition==(not verified and "failed-teardown" or nil),
                   "Provider changed the original closed-role disposition")
            if state.refuseClosed then
                assert(disposition=="failed-teardown","Expected original failed-teardown refusal")
                raise("inert original failed-teardown accounting refused")
            end
            return host_present and {Host=accounting} or {}
        end}
        env.worker_completion={check_release=function(evidence)
            state.checkCalls=state.checkCalls+1;state.checked=evidence
            return worker.check_release(evidence)
        end}
        env.full_module={interrupted=function(start,stopped,observations)
            state.predicateCalls=state.predicateCalls+1
            assert(start==ready and stopped==stops["20/1"] and observations==env.obs,
                   "Full predicate received substituted lifecycle rows")
            if state.predicateThrows then raise("inert original interruption predicate refused") end
            return state.qualified==true
        end}
        state.drain,state.observed=factory(env)
        state.accounting,state.starts,state.stops,state.context=accounting,starts,stops,env.ctx
        return state
    end
    local function unchanged(state,verified)
        local _,current=state.observed()
        assert(current==verified and state.record.primaryFailure==state.primary and state.primary.reason=="connect-ready-B" and
               state.record.result=="fail" and state.record.released==false,
               "Worker disposal changed original collection or primary failure")
    end
    local disposed=fixture("EarlyMovement",false,true,false)
    assert(disposed.drain()==true and disposed.observed()==true and disposed.closedCalls==1 and disposed.checkCalls==1,
           "Failed original Host disposal did not reach the real release checker")
    local disposition=disposed.record.workerDrainDisposition
    assert(disposition.status=="checked" and disposition.collectionVerified==false and disposition.disposalOnly==true and
           disposition.semanticClosureVerified==false and disposed.predicateCalls==0 and table.empty(disposed.stops) and
           disposed.accounting.cancelled==true and disposed.accounting.code==1 and #disposed.accounting.remaining==3,
           "Cancelled empty tree invented semantic worker closure or changed original accounting")
    unchanged(disposed,false)

    -- Join the actual public teardown/release seam to an original accounting
    -- refusal before check_release. Successful disposal is not fabricated.
    local status=import("tools.pipeline.domains.launch.status",{rootdir=ctx.root,anonymous=true})
    local closed=fixture("EarlyMovement",false,true,false)
    closed.refuseClosed=true
    local release_calls=0
    local final=status.teardown("Session failed during connect-ready-B",{},{{reason="Worker cleanup incomplete",
        action=function() return closed.drain()==true end}},function()
        local fault,unconfirmed=status.release_session(closed.context,function()
            release_calls=release_calls+1
            assert(closed.closedCalls==1 and closed.checkCalls==0 and closed.observed()==false,
                   "Provider release preceded the original failed accounting observation")
            return true
        end)
        assert(fault==nil and unconfirmed==nil,"Successful release_session changed its nil return contract")
        return fault,unconfirmed
    end)
    assert(closed.closedCalls==1 and closed.checkCalls==0 and closed.observed()==false and
           closed.record.workerDrainDisposition==nil and closed.predicateCalls==0 and release_calls==1 and
           final.released==false and final.failure=="Session failed during connect-ready-B; Worker cleanup incomplete" and
           table.empty(final.cleaned),"Closed-role refusal skipped release, lost primary failure or gained drain credit")
    unchanged(closed,false)

    local incomplete=fixture("EarlyMovement",true,true,false)
    local ok,reason=pcall(incomplete.drain)
    assert(not ok and tostring(reason):find("original Host-owned worker tree did not drain",1,true) and
           incomplete.observed()==false and incomplete.checkCalls==1 and
           incomplete.record.workerDrainDisposition.status=="refused" and
           incomplete.record.workerDrainDisposition.semanticClosureVerified==false,
           "Missing Shutdown gained verified collection or workers-drained credit")
    unchanged(incomplete,true)

    local clean=fixture("EarlyMovement",true,true,true)
    assert(clean.drain()==true and clean.observed()==true and clean.checkCalls==1 and clean.predicateCalls==0 and
           clean.record.workerDrainDisposition.semanticClosureVerified==true and
           clean.record.workerDrainDisposition.disposalOnly==false,"Valid ordinary clean worker closure changed")
    unchanged(clean,true)

    local hostless=fixture("PendingConnection",false,false,false)
    hostless.starts["20/1"]=nil
    assert(hostless.drain()==true and hostless.observed()==true and hostless.closedCalls==1 and hostless.checkCalls==0 and
           hostless.predicateCalls==0 and hostless.record.workerDrainDisposition==nil,
           "Genuine Hostless disposal changed the original empty-worker branch")
    unchanged(hostless,false)

    local full_clean=fixture("Full",true,true,true)
    full_clean.predicateThrows=true
    assert(full_clean.drain()==true and full_clean.predicateCalls==0 and full_clean.checkCalls==1,
           "Clean Full worker evaluated the interruption predicate")
    local qualified=fixture("Full",true,true,false)
    qualified.qualified=true
    assert(qualified.drain()==true and qualified.observed()==true and qualified.predicateCalls==1 and qualified.checkCalls==1 and
           qualified.checked.qualifiedInterruptions["20/1"]==true and
           qualified.record.workerDrainDisposition.semanticClosureVerified==true,"Qualified original Full interruption lost its join")
    unchanged(qualified,true)
    local unqualified=fixture("Full",true,true,false)
    ok,reason=pcall(unqualified.drain)
    assert(not ok and tostring(reason):find("original Host-owned worker tree did not drain",1,true) and
           unqualified.observed()==false and unqualified.predicateCalls==1 and unqualified.checkCalls==1,
           "Unqualified Full worker gained workers-drained credit")
    local rejected=fixture("EarlyMovement",false,true,false)
    rejected.accounting.post_stop_job_empty=false
    ok,reason=pcall(rejected.drain)
    assert(not ok and tostring(reason):find("original Host-owned worker tree did not drain",1,true) and
           rejected.observed()==false and rejected.checkCalls==1 and rejected.record.workerDrainDisposition.status=="refused",
           "Release-checker refusal gained workers-drained credit")
    unchanged(rejected,false)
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
            assert(request.envs.WRECKSHOP_PAIRED_READY == "EarlyMovement:"..role,"Missing original paired role selector")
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
                request.envs = {WRECKSHOP_PAIRED_READY="EarlyMovement:"..selected_role}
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
        paired_release_history(ctx)
        paired_nomination_contract(ctx)
        protocol_frame_request_contract(ctx)
        provider_worker_drain(ctx)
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
