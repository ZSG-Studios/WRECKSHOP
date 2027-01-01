-- Inert regression for the actual provider lexical scope; no process or credential use.
local function check_paired_connection(ctx)
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local source=assert(io.readfile(path.join(ctx.root,"tools/pipeline/domains/daybreak/connection.lua"),{encoding="binary"}))
    local begin="    local paired_connect_active,paired_connect_failed\n"
    if not source:find(begin,1,true) then begin="    local paired_connect_active,paired_connect_failed\r\n" end
    local finish="    function object.expect(role)"
    local first=assert(source:find(begin,1,true),"Missing paired state boundary")
    local after=assert(source:find(finish,first,true),"Missing paired end boundary")
    assert(not source:find(begin,first+#begin,true) and source:find(finish,1,true)==after and not source:find(finish,after+#finish,true),"Ambiguous production boundaries")
    local names={"object","cleaning","role_exit_unconfirmed","holder_unconfirmed","window","e","hold_until","diagnostic","phase","private_build","ctx","binding","returned","os","raise","pcall","assert","type","tostring"}
    local bindings={}
    for _,name in ipairs(names) do bindings[#bindings+1]="local "..name.."=env."..name end
    local factory=assert(("function(env)\n"..table.concat(bindings,"\n").."\n"..source:sub(first,after-1).."\nreturn object.with_paired_connection\nend"):deserialize(),"Original paired lifecycle did not compile")
    local function fixture(o)
        o=o or {}
        local f={events={},observations={},begins=0,bindings=0,confirms=0,callbacks=0,closes=0,returns=0,clock=1000,e={}}
        local function event(name) f.events[#f.events+1]=name end
        local function fail(message) raise("%s",message) end
        local env={object={},e=f.e,ctx={},pcall=pcall,assert=assert,type=type,tostring=tostring,cleaning=o.cleaning,role_exit_unconfirmed=o.role_unconfirmed,holder_unconfirmed=o.holder_unconfirmed,hold_until=o.hold_until,
            raise=function(format,value) fail(string.format(format,value)) end,os={mclock=function() f.clock=f.clock+1;return f.clock end}}
        if o.existing then f.e.role_start={foreign=true} end
        if o.window then env.window={refuse_start=function() event("window");fail("inert open window") end} end
        env.diagnostic=function(kind)
            assert(kind=="PairedConnection")
            if o.no_diagnostic then return nil end
            local row={status="entered",phases={}};f.observations[#f.observations+1]=row;return row
        end
        env.phase=function(row,stage,status) if row then row.phases[#row.phases+1]={stage=stage,status=status} end end
        env.returned=function(row) assert(row and row.holderClosed==true);row.status="returned";f.returns=f.returns+1 end
        env.binding=function()
            f.bindings=f.bindings+1;event("binding"..f.bindings)
            if o.binding_fail==f.bindings then fail("inert binding failure") end
            if f.e.role_start then assert(f.e.role_start==f.owned,"binding under foreign hold") end
        end
        env.private_build={begin_role_start=function(_,e)
            assert(e==f.e and not e.role_start);f.begins=f.begins+1;event("acquire")
            if o.acquire_error then fail("inert acquisition failure") end
            if not o.unavailable then f.owned={owned=true};e.role_start=f.owned end
        end,confirm_role_start=function(e)
            assert(e==f.e and e.role_start==f.owned);f.confirms=f.confirms+1;event("confirm"..f.confirms)
            if o.confirm_fail==f.confirms then fail("inert holder lost") end
        end,end_role_start=function(e)
            assert(e==f.e and e.role_start==f.owned,"closed foreign holder");f.closes=f.closes+1;event("close")
            e.role_start=nil -- Same ordering as production end_role_start.
            if o.close_error then fail("inert close failure") end
        end}
        f.method=factory(env)
        function f.call(role,action) return f.method(role or "A",function()
            f.callbacks=f.callbacks+1;event("callback");if action then return action(f) end;return true
        end) end
        return f
    end
    local function refused(expected,action)
        local ok,reason=pcall(action)
        assert(not ok and tostring(reason):find(expected,1,true),"Missing actual provider refusal: "..expected.."; got "..tostring(reason))
        return tostring(reason)
    end
    local function sticky(f)
        local b={f.begins,f.bindings,f.callbacks,f.closes}
        refused("paired connection custody unavailable",function() f.call("B") end)
        assert(f.begins==b[1] and f.bindings==b[2] and f.callbacks==b[3] and f.closes==b[4] and f.returns==0,"Failed scope performed later work or reported success")
    end
    local function failed(o,message,callbacks,closes,bindings)
        local f=fixture(o);refused(message,function() f.call("A") end)
        assert(f.callbacks==callbacks and f.closes==closes and f.bindings==bindings,"Failure lifecycle differs")
        assert(f.observations[1] and f.observations[1].status=="failed");sticky(f);return f
    end
    local good=fixture()
    assert(good.call("A")==true)
    assert(table.concat(good.events,",")=="acquire,binding1,confirm1,callback,confirm2,close,binding2","Success order differs")
    assert(good.e.role_start==nil and good.returns==1 and good.observations[1].role=="A")
    refused("scope reused or invalid",function() good.call("A") end)
    assert(good.call("B")==true and good.begins==2 and good.callbacks==2 and good.closes==2 and good.bindings==4 and good.confirms==4 and good.returns==2)
    local quiet=fixture({no_diagnostic=true})
    assert(quiet.call("A")==true and quiet.e.role_start==nil and quiet.callbacks==1 and quiet.closes==1)
    for _,o in ipairs({{cleaning=true},{role_unconfirmed=true},{holder_unconfirmed=true}}) do
        local f=fixture(o);refused("custody unavailable",function() f.call("A") end)
        assert(f.begins==0 and f.callbacks==0 and f.closes==0 and #f.observations==0)
    end
    for _,o in ipairs({{existing=true},{hold_until="unrelated"}}) do
        local f=fixture(o);local original=f.e.role_start
        refused("cannot replace an existing input hold",function() f.call("A") end)
        assert(f.e.role_start==original and f.begins==0 and f.closes==0)
    end
    local window=fixture({window=true})
    refused("inert open window",function() window.call("A") end)
    assert(window.begins==0 and window.callbacks==0 and window.closes==0)
    local invalid=fixture()
    refused("scope reused or invalid",function() invalid.method("Host",function() return true end) end)
    refused("scope reused or invalid",function() invalid.method("A",true) end)
    assert(invalid.begins==0 and invalid.call("A")==true,"Invalid input consumed valid scope")
    failed({acquire_error=true},"inert acquisition failure",0,0,0)
    failed({unavailable=true},"needs a role input holder",0,0,0)
    failed({binding_fail=1},"inert binding failure",0,1,1)
    failed({confirm_fail=1},"inert holder lost",0,1,1)
    failed({confirm_fail=2},"inert holder lost",1,1,1)
    failed({close_error=true},"holder close unconfirmed",1,1,1)
    failed({binding_fail=2},"inert binding failure",1,1,2)
    for _,value in ipairs({false,"truthy"}) do
        local f=fixture();refused("sequence did not complete",function() f.call("A",function() return value end) end)
        assert(f.callbacks==1 and f.closes==1 and f.bindings==1);sticky(f)
    end
    local nil_result=fixture()
    refused("sequence did not complete",function() nil_result.call("A",function() return nil end) end)
    assert(nil_result.closes==1 and nil_result.bindings==1);sticky(nil_result)
    for _,o in ipairs({{},{close_error=true}}) do
        local f=fixture(o)
        local reason=refused("inert primary failure",function() f.call("A",function() raise("%s","inert primary failure") end) end)
        assert(not reason:find("inert close failure",1,true),"Close replaced primary error")
        assert(f.closes==1 and f.bindings==1 and f.callbacks==1)
        assert(f.observations[1].holderClosed==(not o.close_error));sticky(f)
    end
    local nested=fixture()
    assert(nested.call("A",function(f)
        refused("cannot replace an existing input hold",function() f.call("B") end);return true
    end)==true)
    assert(nested.begins==1 and nested.closes==1 and nested.call("B")==true)
    local propagated=fixture()
    refused("cannot replace an existing input hold",function() propagated.call("A",function(f) return f.call("B") end) end)
    assert(propagated.closes==1 and propagated.bindings==1);sticky(propagated)
    for _,replace in ipairs({false,true}) do
        local f=fixture();local foreign={foreign=true}
        refused("input hold replaced",function() f.call("A",function(state)
            state.e.role_start=replace and foreign or nil;return true
        end) end)
        assert(f.closes==0 and f.bindings==1 and f.e.role_start==(replace and foreign or nil),"Closed foreign or ended holder")
        assert(f.observations[1].holderClosed==false);sticky(f)
    end
    return true
end

-- Offline: the Full control hold window over the real hold functions and a fake
-- holder. No process is started. Without control_window the import fails.
-- It does not run binding(): that needs a built helper and roles.
function check(ctx)
    local opt={rootdir=ctx.root,anonymous=true}
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local build=import("tools.pipeline.domains.build.private_files",opt)
    local windows=import("tools.pipeline.domains.daybreak.control_window",opt)
    local function refused(reason,action,...)
        local ok,cause=pcall(action,...)
        assert(not ok and tostring(cause):find(reason,1,true),"missing refusal: "..reason)
    end

    local same,checks,closed=true,0,0
    local holder={check=function() checks=checks+1;return same end,close=function() closed=closed+1;return true end}
    local function open_holder() return holder end
    local e,full,held={},0,0
    -- Stands for binding(): a held answer asks the holder, an unheld one is complete.
    local function verify()
        if e.role_start then build.confirm_role_start(e);held=held+1 else full=full+1 end
    end
    local window=windows.new(build,{},e,verify,open_holder)

    -- Outside the window every operation is verified completely.
    assert(not window.active(),"window open before open")
    window.refuse_start()
    verify()
    assert(full==1 and held==0 and checks==0,"outside operation reused a hold")
    refused("no open control window",window.close)
    refused("outlasts the role input holder",window.open,240001)
    assert(e.role_start==nil and checks==0,"refused window opened a holder")

    local times={}
    window.open(240000,times)
    assert(times.holderReadyMs and times.verifiedMs,"opening times not recorded")
    assert(window.active() and held==1 and full==1,"window did not verify under its hold")
    verify()
    assert(held==2 and checks==2,"held operation did not ask the holder")
    refused("role start inside the control window",window.refuse_start)
    refused("free role input hold",window.open,0)

    -- The end asks the holder, releases it and verifies completely again.
    window.close(times)
    assert(times.closingMs and times.reverifiedMs,"closing times not recorded")
    assert(not window.active() and closed==1 and checks==3 and full==2 and e.role_start==nil,
        "window end did not release and verify")

    -- A changed input inside the window refuses, and stays refused.
    window.open(0)
    same=false
    refused("held role inputs changed or holder lost",verify)
    same=true
    refused("held role inputs changed or holder lost",verify)
    refused("held role inputs changed or holder lost",window.close)
    assert(window.active() and full==2,"refused window fell back to an unheld check")
    window.drop();build.end_role_start(e)
    assert(not window.active() and closed==2,"cleanup did not end the hold")

    -- A hold ended or replaced by someone else refuses.
    window.open(0)
    build.end_role_start(e)
    refused("ended or replaced",window.active)
    build.begin_role_start({},e,open_holder)
    refused("ended or replaced",window.active)
    window.drop()
    refused("free role input hold",window.open,0)
    build.end_role_start(e)

    -- No holder available: the window refuses before any verification.
    local bare={}
    local none=windows.new(build,{},bare,function() raise("verified without a holder") end)
    refused("needs a role input holder",none.open,0)
    assert(check_paired_connection(ctx),"Actual paired provider lifecycle failed")
    return true
end
