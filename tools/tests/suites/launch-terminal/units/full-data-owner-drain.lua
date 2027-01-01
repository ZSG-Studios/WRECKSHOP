-- Actual Full owner methods with inert collaborators; no native process or live data.
local pcall = import("lib.lua.pcall",{anonymous=true})
local next = import("lib.lua.next",{anonymous=true})
local error = import("lib.lua.error",{anonymous=true})
local setmetatable = import("lib.lua.setmetatable",{anonymous=true})
local function load_body(source, name, bindings)
    local standard = {
        assert=assert, type=type, ipairs=ipairs, pairs=pairs, tonumber=tonumber,
        coroutine={wrap=coroutine.wrap}, math={min=math.min,max=math.max,floor=math.floor},
        table={insert=table.insert,sort=table.sort},
    }
    for key, value in next, standard do bindings[key] = value end
    -- Match the existing Xmake actual-source factory convention. Every current
    -- production dependency is explicitly lexical; never load an alternate file.
    local names={"assert","type","ipairs","pairs","tonumber","coroutine","math","table","import","raise","os"}
    local locals={}
    for _, key in ipairs(names) do locals[#locals+1]="local "..key.."=env."..key end
    local factory=assert(("function(env)\n"..table.concat(locals,"\n")..
        "\nlocal open,after_terminal,completion\n"..source..
        "\nreturn {open=open,after_terminal=after_terminal,completion=completion}\nend"):deserialize(),
        "Actual "..name.." body did not compile")
    return factory(bindings)
end

local function refuses(action, message)
    local ok, reason = pcall(action)
    assert(not ok and tostring(reason):find(message, 1, true), tostring(reason))
end

local function handle()
    local value = {closes = 0, _close = function() end}
    function value:cdata() if self.closes == 0 then return self end end
    function value:close()
        assert(self:cdata(), "duplicate close")
        self.closes = self.closes + 1
    end
    return value
end

local function buffer(text)
    return {text = text, str = function(self, first, last) return self.text:sub(first, last) end}
end

local function reader(storage, steps)
    local endpoint = handle()
    endpoint.reads = 0
    function endpoint:read(original, size, options)
        assert(self:cdata() and original == storage and size == 4097 and not options.block)
        self.reads = self.reads + 1
        local step = steps[self.reads]
        assert(step~=nil, "unexpected read")
        if type(step) == "string" then
            storage.text = step
            return #step
        end
        if type(step) == "table" then
            if step.throw then error(step.throw,0) end
            if step.invalid then return false end
            return step[1], step[2]
        end
        return step
    end
    return endpoint
end

local function check_drain(drain)
    for _, row in ipairs({
        {0, true, nil, "zero"},
        {64, true, "input-eof", "native-error-reported"},
        {104, true, "invocation", "native-error-report-unavailable"},
        {168, true, "invocation", "caught-panic-at-boundary"},
        {216, false, "invocation", "native-output-flush-unavailable"},
        {241, false, nil, "unqualified-terminal"},
        {"64", false, nil, "unqualified-terminal"},
        {nil, false, nil, "unqualified-terminal"},
    }) do
        local flushed, stage, family = drain.completion(row[1])
        assert(flushed == row[2] and stage == row[3] and family == row[4])
    end

    local stdout, stderr = buffer(), buffer()
    local out, err = reader(stdout, {"chunk", 0, -1}), reader(stderr, {-1})
    local out_writer, err_writer = handle(), handle()
    local streams = {
        {reader=out, writer=out_writer, buffer=stdout, raw="prefix:", limit=8192},
        {reader=err, writer=err_writer, buffer=stderr, raw="", limit=512},
    }
    local function close(endpoint) endpoint:close() end
    refuses(function() drain.after_terminal(streams, function() end, close, false) end,
        "original native output completion unavailable")
    assert(out_writer.closes == 0 and err_writer.closes == 0 and out.reads == 0 and err.reads == 0)
    local passes = 0
    refuses(function()
        drain.after_terminal(streams, function()
            assert(out_writer.closes == 1 and err_writer.closes == 1)
            passes = passes + 1
            assert(passes < 2, "fixture interrupted between drain rounds")
        end, close, true)
    end, "fixture interrupted between drain rounds")
    assert(streams[1].raw == "prefix:chunk" and not streams[1].eof and streams[2].eof)
    drain.after_terminal(streams, function()
        passes = passes + 1
        assert(passes <= 4 and not streams[1].eof and streams[2].eof)
    end, close, true)
    assert(streams[1].eof and streams[2].eof and streams[1].raw == "prefix:chunk")
    assert(out.reads == 3 and err.reads == 1 and passes == 4)
    assert(out_writer.closes == 1 and err_writer.closes == 1)
end

local function fixture(source, drain, plan)
    local clock, waits, kills, opened, allocated = 100, 0, 0, 0, 0
    local trace, writes, record = {}, {}, {}
    local stdout, stderr = buffer(), buffer()
    local out, err = reader(stdout, plan.out), reader(stderr, plan.err)
    local input, request, output, errors, child = handle(), handle(), handle(), handle(), handle()
    local endpoints = {input=input, request=request, out=out, err=err, output=output, errors=errors, child=child}
    local clock_fault = false
    local ctx = {host="windows", cancelled=function() return plan.cancelled == true end}
    if plan.diagnostic == "clock" then
        setmetatable(ctx, {__index=function(_, key)
            if key == "launch_record" then clock_fault = true; return record end
        end})
    elseif plan.diagnostic == "sink" then
        ctx.launch_record = setmetatable({}, {__newindex=function() error("fixture sink fault", 0) end})
    elseif plan.diagnostic == "malformed" then
        ctx.launch_record = true
    elseif plan.diagnostic ~= "absent" then
        ctx.launch_record = record
    end
    local function event(name) trace[#trace + 1] = {name=name, at=clock} end
    for name, endpoint in pairs(endpoints) do
        local label, close = name, endpoint.close
        endpoint.close = function(self)
            event("close:" .. label)
            close(self)
            if plan.close_fault == label then error("fixture ambiguous close: " .. label, 0) end
        end
    end
    local function track_reads(name, endpoint)
        local read = endpoint.read
        endpoint.read = function(self, ...)
            event("read:" .. name)
            local n, detail = read(self, ...)
            if type(n)=="number" and n < 0 and detail == nil then event("eof:" .. name) end
            return n, detail
        end
    end
    track_reads("out", out)
    track_reads("err", err)
    function request:write(storage, options)
        assert(self:cdata() and options.block == true and options.timeout > 0)
        event("write")
        writes[#writes + 1] = storage.text
        if #writes == plan.fault_write then
            if plan.throw_write then error("fixture write raised", 0) end
            return #storage.text - 1
        end
        return #storage.text
    end
    function child:wait(timeout)
        assert(self:cdata())
        waits = waits + 1
        event(timeout == 0 and "poll" or "wait")
        if kills > 0 then
            assert(timeout == plan.forced_wait and clock == plan.forced_at, "forced wait budget differs")
            return 1, plan.forced_status
        end
        assert(timeout == 0 and waits <= (plan.terminal_poll or 1100), "unexpected wait")
        if waits == plan.wait_fault then error("fixture poll raised", 0) end
        if waits == plan.terminal_poll then return 1, plan.status end
        return 0
    end
    function child:kill()
        kills = kills + 1
        event("kill")
        error("fixture kill raced with terminal", 0)
    end

    local imports = {
        ["lib.lua.pcall"]=pcall,
        ["core.base.bytes"]=function(value)
            if type(value) == "string" then return buffer(value) end
            allocated = allocated + 1
            assert(value == 4097 and allocated <= 2)
            return allocated == 1 and stdout or stderr
        end,
        ["core.base.pipe"]={openpair=function(mode, size)
            opened = opened + 1
            assert(size == 8192)
            if opened == 1 then assert(mode == "BA"); return input, request end
            assert(mode == "AB" and opened <= 3)
            if opened == 2 then return out, output end
            return err, errors
        end},
        ["core.base.process"]={openv=function(path, args, options)
            assert(path == "fixture-only" and #args == 1 and args[1] == "--full-data")
            assert(options.curdir == "fixture-only" and next(options.envs) == nil)
            assert(options.stdin == input and options.stdout == output and options.stderr == errors)
            return child
        end},
        pipe_drain={
            after_terminal=drain.after_terminal,
            completion=function(status)
                local flushed, stage, family = drain.completion(status)
                event(flushed and "flush:qualified" or "flush:unqualified")
                return flushed, stage, family
            end,
        },
    }
    local full = load_body(source, "full_io.lua", {
        import=function(name) return assert(imports[name], "unexpected import " .. name) end,
        raise=function(format, ...) error(string.format(format, ...), 0) end,
        os={
            scriptdir=function() return "fixture-only" end,
            mclock=function()
                if clock_fault then clock_fault = false; error("fixture diagnostic clock fault", 0) end
                return clock
            end,
            sleep=function(ms) assert(ms == 1); clock = clock + ms end,
        },
    })
    local function bind() return {path="fixture-only",sha256="fixture",receiptSha256="fixture"} end
    local function start() return full.open(ctx, {envs={}}, bind, "fixture-only", 10000) end
    return {start=start, ctx=ctx, record=record, trace=trace, writes=writes, endpoints=endpoints,
        stdout=stdout, stderr=stderr, kills=function() return kills end,
        clock=function() return clock end, advance=function(ms) clock = clock + ms end}
end

local function order(f, names)
    local matched = 1
    for _, found in ipairs(f.trace) do
        if found.name == names[matched] then matched = matched + 1 end
    end
    assert(matched == #names + 1, "missing ordered event " .. tostring(names[matched]))
end

local function released(f, owner)
    assert(f.ctx.daybreak_full_custody == nil and next(owner.transportBuffers) == nil)
    for name, endpoint in pairs(f.endpoints) do assert(endpoint.closes == 1, name) end
    assert(owner.abort() == true)
    for name, endpoint in pairs(f.endpoints) do assert(endpoint.closes == 1, name) end
end

local function sticky(f, owner, reason)
    assert(owner and f.ctx.daybreak_full_custody == owner)
    assert(owner.transportBuffers[1] == f.stdout and owner.transportBuffers[2] == f.stderr)
    local events = #f.trace
    refuses(owner.abort, reason)
    for i = events + 1, #f.trace do
        assert(f.trace[i].name:find("flush:", 1, true) == 1, "sticky retry touched transport")
    end
    assert(f.ctx.daybreak_full_custody == owner and owner.transportBuffers[1] == f.stdout)
end

local function continuations_refuse(f,owner)
    -- A later complete command must not clear an earlier uncertainty latch.
    for _, action in ipairs({function() owner.submit("retry") end,function() owner.read_closed(true) end}) do
        local events,writes=#f.trace,#f.writes
        refuses(action,"Full original IO uncertainty retained")
        assert(#f.writes==writes,"uncertain continuation wrote another command")
        for index=events+1,#f.trace do
            assert(f.trace[index].name:find("flush:",1,true)==1,"uncertain continuation touched original transport")
        end
        assert(f.ctx.daybreak_full_custody==owner and owner.transportBuffers[1]==f.stdout)
    end
end

local function normal_plan()
    return {out={"ready\n","submitted\n","result 3\nabc",0,0,-1},
        err={0,0,0,0,0,-1}, terminal_poll=4, status=0}
end

local function normal(source, drain)
    local f = fixture(source, drain, normal_plan())
    local owner = f.start()
    assert(owner.submit("request"))
    refuses(function() owner.read_closed(false) end, "original Host close must precede")
    assert(#f.writes == 1 and owner.read_closed(true) == "abc")
    assert(table.concat(f.writes) == "Submit 7\nrequest\nReadClosed\nResultDrained\n")
    order(f, {"flush:qualified","close:output","close:errors","eof:out","eof:err","close:request","close:child"})
    assert(f.kills() == 0)
    released(f, owner)
end

local function cooperate(source, drain, submitted, diagnostic, early_eof)
    local plan = {out={"ready\n","svc",0,-1}, err={0,0,"err",-1},
        terminal_poll=4, status=64, diagnostic=diagnostic}
    if early_eof then plan.err = {0,-1} end
    if submitted then
        table.insert(plan.out, 2, "submitted\n")
        table.insert(plan.err, 2, 0)
        plan.terminal_poll = 5
    end
    local f = fixture(source, drain, plan)
    local owner = f.start()
    if submitted then assert(owner.submit("request") and f.writes[1] == "Submit 7\nrequest\n") end
    local first = #f.trace
    assert(owner.abort())
    assert(f.trace[first+1].name == "poll" and f.trace[first+2].name == "close:request")
    if early_eof then
        order(f, {"close:request","read:out","eof:err","poll","read:out","poll",
            "flush:qualified","close:output","close:errors","eof:out","close:child"})
        assert(f.endpoints.err.reads == 2)
    else
        order(f, {"close:input","close:request","read:out","read:err","poll","read:out","read:err",
            "poll","flush:qualified","close:output","close:errors","eof:out","eof:err","close:child","close:out","close:err"})
    end
    assert(f.kills() == 0 and f.clock() == 101 and #f.writes == (submitted and 1 or 0))
    if diagnostic == nil then
        local r = assert(f.record.fullDataCleanup)
        assert(r.status == "released" and r.stage == "ownership-release" and r.allowanceEndMs == 2100)
        assert(r.stdoutBytes == 3 and r.stderrBytes == (early_eof and 0 or 3) and r.stdoutEof and r.stderrEof)
        assert(r.terminalQualified and r.requestClosed and r.childClosed and r.endpointsClosed)
    end
    released(f, owner)
end

local function hard_read(source, drain, diagnostic)
    local f = fixture(source, drain, {
        out={"ready\n","consumed",-1}, err={0,{-1,"fixture read fault"},-1},
        terminal_poll=2,status=64,diagnostic=diagnostic,
    })
    local owner = f.start()
    refuses(owner.abort, "original terminal read failed")
    assert(f.endpoints.out.reads == 2 and f.endpoints.err.reads == 2)
    sticky(f, owner, "Full original IO uncertainty retained")
    if diagnostic == nil then
        local r = f.record.fullDataCleanup
        assert(r.status == "retained" and r.firstFailureStage == "terminal-drain" and r.stage == "terminal-drain")
        assert(r.stdoutBytes == 8 and r.stderrBytes == 0 and r.transportUnconfirmed and r.allowanceEndMs == 2100)
        for _, value in pairs(r) do assert(value ~= "consumed" and value ~= "fixture read fault") end
    end
end

local function write_fault(source, drain, step, throws, message)
    local plan = normal_plan()
    plan.fault_write, plan.throw_write = step, throws
    local f = fixture(source, drain, plan)
    local owner = f.start()
    if step == 1 then
        refuses(function() owner.submit("request") end, message)
    else
        assert(owner.submit("request"))
        refuses(function() owner.read_closed(true) end, message)
    end
    continuations_refuse(f,owner)
    sticky(f, owner, "Full original IO uncertainty retained")
    assert(f.endpoints.request.closes == 0 and f.kills() == 0 and #f.writes == step)
end

local function retrieval_fault(source,drain,route,channel,kind)
    local plan=normal_plan()
    local index=route=="receive" and 2 or 4
    local steps=channel=="stdout" and plan.out or plan.err
    local failure="fixture retrieval fault"
    steps[index]=kind=="throw" and {throw=failure} or kind=="invalid" and {invalid=true} or {-1,failure}
    local f=fixture(source,drain,plan)
    local owner=f.start()
    local action
    if route=="receive" then action=function() owner.submit("request") end
    else assert(owner.submit("request"));action=function() owner.read_closed(true) end end
    local reason=kind=="throw" and failure or route=="terminal" and "Full terminal read failed" or
        channel=="stdout" and "Full data helper closed/refused" or "Full error stream read failed"
    refuses(action,reason)
    local stage=(route=="receive" and "normal-" or "terminal-")..channel.."-read"
    local report=assert(f.record.fullDataCleanup,"reader fault disposition missing")
    assert(report.transportUnconfirmed and report.firstFailureStage==stage,"reader fault stage or latch differs")
    assert((channel=="stdout" and f.endpoints.out or f.endpoints.err).reads==index,"reader fault not reached")
    continuations_refuse(f,owner)
    sticky(f,owner,"Full original IO uncertainty retained")
    assert(f.record.fullDataCleanup.firstFailureStage==stage,"reader fault first stage changed")
end

local function normal_early_eof(source,drain)
    local plan=normal_plan()
    -- stderr EOF arrives on the first normal post-ack poll while child still
    -- runs; there must be no second read of that original stream.
    plan.err={0,0,0,-1}
    plan.out={"ready\n","submitted\n","result 3\nabc",0,0,0,-1}
    plan.terminal_poll=5
    local f=fixture(source,drain,plan)
    local owner=f.start()
    assert(owner.submit("request") and owner.read_closed(true)=="abc")
    assert(f.endpoints.err.reads==4 and f.endpoints.out.reads==7,"normal terminal polling reread retained EOF")
    order(f,{"eof:err","poll","read:out","poll","flush:qualified","close:output","close:errors","eof:out","close:child"})
    released(f,owner)
end

local function no_idle_boundary(source, drain, case)
    local plan = {out={"ready\n","submitted\n"}, err={0,0,0},
        forced_at=100,forced_wait=2000,forced_status=216}
    if case == "suffix" then plan.out[2] = "submitted\nextra" end
    if case == "ack-eof" then plan.out[2] = "sub"; plan.out[3] = -1 end
    if case == "result-eof" then plan.out[3] = "result 3\na"; plan.out[4] = -1; plan.err[4] = 0 end
    if case == "poll-race" then plan.wait_fault = 3 end
    if case == "pre-ready" then plan.out[1] = "unexpected\n" end
    if case == "cancelled" then plan.cancelled = true end
    local f = fixture(source, drain, plan)
    if case == "pre-ready" or case == "cancelled" then
        refuses(f.start, "native flush unavailable")
        if case == "cancelled" then
            assert(f.endpoints.out.reads == 0 and f.endpoints.err.reads == 0)
        else
            assert(f.endpoints.out.reads == 1 and f.endpoints.err.reads == 1)
        end
    else
        local owner = f.start()
        if case == "result-eof" then
            assert(owner.submit("request"))
            refuses(function() owner.read_closed(true) end, "Full data helper closed/refused")
            assert(#f.writes == 2)
        else
            local expected = case == "ack-eof" and "Full data helper closed/refused" or "Full request publication refused"
            if case == "poll-race" then plan.out[2] = "submitted\nsuffix" end
            refuses(function() owner.submit("request") end, expected)
            assert(#f.writes == 1)
        end
        refuses(owner.abort, "native flush unavailable")
    end
    assert(f.kills() == 1 and f.endpoints.request.closes == 0 and f.endpoints.output.closes == 0
        and f.endpoints.errors.closes == 0)
    sticky(f, f.ctx.daybreak_full_custody, "Full original IO uncertainty retained")
end

local function timeout(source, drain)
    local plan = {out={"ready\n"},err={0},forced_at=1100,forced_wait=1000,forced_status=216}
    for i = 2, 1001 do plan.out[i] = 0; plan.err[i] = 0 end
    local f = fixture(source, drain, plan)
    local owner = f.start()
    refuses(owner.abort, "native flush unavailable")
    assert(f.clock() == 1100 and f.kills() == 1 and f.endpoints.request.closes == 1)
    assert(f.endpoints.out.reads == 1001 and f.endpoints.err.reads == 1001)
    assert(f.endpoints.output.closes == 0 and f.endpoints.errors.closes == 0)
    f.advance(1000)
    -- Existing uncertainty refuses before revisiting the allowance check.
    sticky(f, owner, "Full original IO uncertainty retained")
    local r = f.record.fullDataCleanup
    assert(r.observedMs == 2100 and r.allowanceEndMs == 2100 and r.firstFailureStage == "native-flush-qualification")
end

local function close_fault(source, drain, site, route)
    local plan = normal_plan()
    plan.close_fault = site
    if route == "abort" then
        plan.out, plan.err, plan.terminal_poll, plan.status = {"ready\n",-1}, {0,-1}, 2, 64
        if site == "request" then plan.terminal_poll = 3 end
    elseif route == "acquisition" then
        plan.terminal_poll, plan.status = 1, 64
        plan.out, plan.err = {-1}, {-1}
    end
    local f = fixture(source, drain, plan)
    local owner
    if route == "acquisition" then
        local ok = pcall(f.start)
        assert(not ok and f.endpoints.input.closes == 1, "acquisition close did not raise after clearing cdata")
        owner = f.ctx.daybreak_full_custody
    else
        owner = f.start()
        local operation = owner.abort
        if route == "normal" then
            assert(owner.submit("request"))
            operation = function() owner.read_closed(true) end
        end
        local expected = "fixture ambiguous close: " .. site
        if route == "abort" and (site == "child" or site == "out") then expected = "child cleanup unresolved" end
        refuses(operation, expected)
        assert(f.endpoints[site].closes == 1)
    end
    local initial = f.record.fullDataCleanup
    sticky(f, owner, "Full original IO uncertainty retained")
    local retry = assert(f.record.fullDataCleanup)
    assert(retry.status == "retained" and retry.firstFailureStage
        and retry.firstFailureStage ~= "transport-preconditions")
    if initial and initial.firstFailureStage then
        assert(retry.firstFailureStage == initial.firstFailureStage)
    end
end

local function exercise(full_io_source, pipe_drain_source)
    local drain = load_body(pipe_drain_source, "pipe_drain.lua", {
        os={sleep=function(ms) assert(ms == 1) end},
    })
    check_drain(drain)
    normal(full_io_source, drain)
    normal_early_eof(full_io_source,drain)
    cooperate(full_io_source, drain, false)
    cooperate(full_io_source, drain, true)
    cooperate(full_io_source, drain, false, nil, true)
    hard_read(full_io_source, drain)
    for _, diagnostic in ipairs({"absent","clock","malformed","sink"}) do
        cooperate(full_io_source, drain, false, diagnostic)
        hard_read(full_io_source, drain, diagnostic)
    end
    write_fault(full_io_source, drain, 1, false, "Full request input incomplete")
    write_fault(full_io_source, drain, 1, true, "fixture write raised")
    write_fault(full_io_source, drain, 2, false, "Full close request incomplete")
    write_fault(full_io_source, drain, 3, false, "Full result drain acknowledgement incomplete")
    for _, route in ipairs({"receive","terminal"}) do
        for _, channel in ipairs({"stdout","stderr"}) do
            for _, kind in ipairs({"detail","throw","invalid"}) do
                retrieval_fault(full_io_source,drain,route,channel,kind)
            end
        end
    end
    for _, case in ipairs({"suffix","ack-eof","result-eof","pre-ready","cancelled","poll-race"}) do
        no_idle_boundary(full_io_source, drain, case)
    end
    timeout(full_io_source, drain)
    for _, site in ipairs({"request","output","child","out"}) do
        close_fault(full_io_source, drain, site, "abort")
    end

    -- Keep each known-red owning path visible in one authorized invocation.
    local faults = {}
    local function check(route, site)
        local ok, reason = pcall(close_fault, full_io_source, drain, site, route)
        if not ok then faults[#faults + 1] = route .. "/" .. site .. ": " .. tostring(reason) end
    end
    for _, site in ipairs({"output","request","child","out"}) do check("normal", site) end
    check("acquisition", "input")
    assert(#faults == 0, table.concat(faults, "\n"))
    return true
end

function check(ctx,work)
    assert(type(ctx.root)=="string" and type(work)=="string" and not ctx.cancelled(),"Full owner fixture context differs")
    local root=path.join(ctx.root,"tools/pipeline/domains/daybreak")
    local full=assert(io.readfile(path.join(root,"full_io.lua"),{encoding="binary"}),"Actual Full IO source missing")
    local drain=assert(io.readfile(path.join(root,"pipe_drain.lua"),{encoding="binary"}),"Actual drain source missing")
    assert(exercise(full,drain),"Actual Full owner controls failed")
    assert(not ctx.cancelled(),"Full owner fixture cancelled")
    return true
end
