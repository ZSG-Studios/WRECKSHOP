-- One non-gameplay process observes both ends of one Windows reservation.
-- These local observations never supply a review or a same-boot verdict.
local pcall = import("lib.lua.pcall",{anonymous=true})
local data = import("data",{rootdir=path.join(os.scriptdir(),"../../core"),anonymous=true})
local reason = import("reason",{rootdir=os.scriptdir(),anonymous=true})

local function positive(n)
    return type(n) == "number" and n > 0 and n % 1 == 0 and n <= 9007199254740991
end

local function counter(raw)
    local n = type(raw) == "string" and tonumber(raw)
    assert(positive(n) and string.format("%.0f",n) == raw,"Inexact contact QPC observation")
    return n
end

local function read(dir,name,expected)
    local file = path.join(dir,name)
    assert(os.isfile(file) and not os.islink(file),"Missing original contact clock source")
    local sha = hash.sha256(file):upper()
    local row = data.read(file)
    assert((not expected or expected == sha) and hash.sha256(file):upper() == sha and row.schema == 1,
           "Changed original contact clock source")
    return row,sha
end

local function observe(dir,phase,proof)
    local row,sha = read(dir,"clock-" .. phase .. ".json")
    assert(row.platform == "Windows" and row.clock == "QPC" and row.phase == phase and
           row.reservation == proof.reservation and row.capture == proof.capture and row.pid == proof.pid and
           positive(row.token) and positive(row.frequency) and type(row.observation) == "string" and
           #row.observation == 32 and row.observation:match("^[0-9a-f]+$"),"Unbound original QPC observation")
    counter(row.counter)
    return row,sha
end

local function request_terminal(dir,proof)
    local file = path.join(dir,"terminal.request")
    local pending = file .. ".pending"
    for _,name in ipairs({file,pending,path.join(dir,"clock-terminal.json")}) do
        assert(not os.exists(name) and not os.islink(name),"Reused contact clock terminal")
    end
    local payload = proof.capture .. ":" .. proof.observation
    io.writefile(pending,payload,{encoding="binary"})
    assert(io.readfile(pending,{encoding="binary"}) == payload,"Incomplete contact clock request")
    os.mv(pending,file)
    assert(os.isfile(file) and not os.islink(file) and not os.exists(pending),"Missing contact clock request")
end

-- Wrap Prepare and role supervision together. Always close the observer, even
-- if the original provider or an owned role fails before collection.
function run(ctx,process,deadline,body,input)
    local record = ctx.launch_record
    assert(ctx.command == "live-session" and input.mode == "ContactDenial" and input.contact and
           ctx.host == "windows" and ctx.target == "windows" and ctx.target_arch == "x86_64" and
           not ctx.offline and not ctx.slot and not record.contactClock and not ctx.contact_scope_observation,
           "Expected one original Windows contact reservation")
    local dir = path.join(ctx.work_dir,"contact-clock")
    local image = process.prepare(ctx)
    local proof = {reservation=hash.uuid4():gsub("%-",""):lower(),directory="contact-clock",
                   imageSha256=hash.sha256(image):upper()}
    record.contactClock = proof
    local phase = record.phase
    local handle = process.start(ctx,{dir=dir,cwd=ctx.root,deadline=deadline,timeout_ms=math.floor(deadline-os.mclock()),
        argv={image,"contact-clock",dir,proof.reservation},stream_status=true,logs_only=true,
        verify=function(actual,script)
            assert(actual == image and not script and hash.sha256(actual):upper() == proof.imageSha256,
                   "Changed contact clock observer")
        end})
    local attempt = handle.attempt
    local scope,result,collection,selection
    local ok,problem = pcall(function()
        record.phase = "observe-contact-clock"
        while not os.isfile(path.join(dir,"clock-start.json")) do
            assert(not ctx.cancelled() and os.mclock() < deadline and not handle.poll(15),
                   "Contact clock unavailable before preparation")
        end
        local running,digest = read(dir,"running.json")
        assert(running.capture == attempt.capture and positive(running.pid),"Different original contact observer")
        attempt.runningSha256 = digest
        proof.capture,proof.pid,proof.runningSha256 = running.capture,running.pid,digest
        local start,sha = observe(dir,"start",proof)
        assert(not handle.child_exit() and not handle.poll(0) and not ctx.cancelled() and os.mclock() < deadline,
               "Contact observer exited before preparation")
        proof.observation,proof.token,proof.frequency = start.observation,start.token,start.frequency
        proof.startSha256,proof.startCounter = sha,start.counter
        proof.observationRef = "contact-clock/clock-start.json#" .. sha
        proof.domainRef = "Windows/QPC/" .. start.observation
        scope = {Owner=record,Platform="Windows",Clock="QPC",Token=start.token,Frequency=start.frequency,
                 ObservationRef=proof.observationRef,DomainRef=proof.domainRef}
        ctx.contact_scope_observation = scope
        record.phase = phase
        result,collection,selection = body()
    end)
    local primary = ctx.launch_failure
    local finishing = false
    local closed,shut = pcall(function()
        assert(scope and not handle.child_exit() and not handle.poll(0) and not ctx.cancelled() and
               os.mclock() < deadline,"Missing contact observer at terminal")
        request_terminal(dir,proof)
        finishing = true
        local terminal = handle.finish()
        assert(attempt.closed and attempt.exitSha256 and terminal.pid == proof.pid and terminal.code == 0 and
               terminal.accounting_complete == true and terminal.cleanup_failed == false,"Contact clock drain unavailable")
        read(dir,"clock-start.json",proof.startSha256)
        local last,sha = observe(dir,"terminal",proof)
        assert(last.token == proof.token and last.observation == proof.observation and last.frequency == proof.frequency
               and counter(last.counter) > counter(proof.startCounter),"Contact QPC continuity unavailable")
        proof.endCounter,proof.endSha256 = last.counter,sha
        proof.exitSha256,proof.terminalSha256 = attempt.exitSha256,attempt.terminal_sha256
    end)
    if not finishing then
        pcall(handle.cancel)
        pcall(handle.finish,true)
    end
    ctx.contact_scope_observation = nil
    proof.closed = closed
    if not ok or not closed then
        -- Keep the first cause (WS-235): the supervisor's reason, else what ended the session or the observer.
        local cause = problem
        if ok then cause = shut end
        record.failureCode = record.failureCode or reason.code(primary or cause)
        ctx.launch_failure = primary or (ok and "Contact clock closure unavailable" or "Contact session failed during " .. record.phase)
        raise("%s",ctx.launch_failure)
    end
    return result,collection,selection
end

-- Apply only to the already-joined original client observations.
function bind(record,selection,closed,causal)
    local proof,scope = record.contactClock,closed.SharedScope
    local domain = closed.Inputs.Evidence.QpcOrder.Domain
    assert(proof.closed == true and scope.Platform == "Windows" and scope.Clock == "QPC" and
           scope.ObservationRef == proof.observationRef and scope.WindowsInstance == proof.token and
           selection.WindowsInstance == proof.token and selection.QpcDomainRef == proof.domainRef and
           scope.DomainRef == proof.domainRef and domain.DomainRef == proof.domainRef and domain.Frequency == proof.frequency,
           "Contact scope differs from the original native observation")
    assert(positive(causal.baselineLower) and positive(causal.bootstrap) and
           positive(causal.offer) and positive(causal.offerUpper) and
           counter(proof.startCounter) < causal.baselineLower and causal.baselineLower < causal.bootstrap and
           causal.bootstrap < causal.offer and causal.offer < causal.offerUpper and
           causal.offerUpper < counter(proof.endCounter),
           "Contact presenter ordering outside the observed QPC interval")
end
