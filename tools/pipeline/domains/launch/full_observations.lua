-- Full collection joins original observations. It does not issue the
-- independent expiry receipt or attest the outcome of the scenario.
local gameplay = path.join(os.scriptdir(),"../gameplay")
local opts = {rootdir=path.join(gameplay,"session"),anonymous=true}
local src = import("sources",opts)
local identity = import("identity",opts)

-- The Host is still writing when B:2 exits. Pin the entire observed
-- prefix, including any bytes of an in-progress last record.
-- Only a complete commit can supply the observed tick.
local function latest(raw,data)
    local count,selected,line,offset = 0,nil,nil,1
    while true do
        local ending = raw:find("\n",offset,true)
        if not ending then break end
        local text = raw:sub(offset,ending-1)
        offset = ending+1
        count = count+1
        if text:find('"laneCommit"',1,true) then selected,line=text,count end
    end
    local row = data.decode(assert(selected,"Missing observed Host commit at B:2 exit"),"Host at B:2 exit")
    assert(row.kind == "laneCommit" and row.sequence == line-1 and src.positive(row.tick) and
        row.snapshotStatus == "observed","Missing exact committed Host tick at B:2 exit")
    return row.tick,line
end

function observe_crash(root,host,child,core)
    local attempt = child.handle.attempt
    local exit,digest = child.handle.child_exit(true)
    if not exit then return end
    assert(child.role == "BClean" and child.attempt == 2 and host.role == "Host" and
        exit.pid == child.pid and exit.capture == child.capture and type(exit.code) == "number" and
        exit.code ~= 0 and src.pin(digest) and not attempt.crashObservation,
        "Missing original B:2 exit")
    local file = path.join(root,"Host.trace.jsonl.authority.jsonl")
    assert(os.isfile(file) and not os.islink(file),"Missing live Host journal")
    local raw = io.readfile(file,{encoding="binary"})
    local tick,line = latest(raw,identity.codec(gameplay,core))
    attempt.crashObservation = {hostPid=host.pid,hostCapture=host.capture,pid=exit.pid,capture=exit.capture,
        code=exit.code,exitSha256=digest,bytes=#raw,sha256=src.digest(raw),line=line,tick=tick}
end

local function barriers(root,joined,roles,samples,data)
    local pending,count = {},0
    for _,role in pairs(roles) do
        for name,pin in pairs(role.barriers or {}) do
            assert(not pending[pin] and src.pin(pin),"Duplicate or invalid Full barrier")
            pending[pin],count = {name=name,role=role},count+1
        end
    end
    for i=1,count do
        local file = path.join(root,"daybreak-barrier-"..i..".json")
        local raw,pin = src.read(file)
        local expected = assert(pending[pin],"Unbound original Full barrier")
        local proof = data.decode(raw,"Full barrier")
        local role,sample = expected.role,assert(samples[expected.name])
        assert(proof.schemaVersion == 1 and proof.name == expected.name and proof.role == role.role and
            proof.pid == role.pid and proof.attempt == role.attempt and proof.capture == role.capture and
            proof.identity == role.identity and proof.run == joined.sessionId and proof.session == joined.sessionId and
            proof.source.originalRef == sample.originalRef and proof.source.originalRaw == sample.originalRaw,
            "Original Full barrier differs from the retained observation")
        pending[pin] = nil
    end
end

local function retirement(roles,phases,plan,journal,raw,limit,data)
    local host,old = roles.Host,roles.BClean
    local mark = assert(old.crashObservation,"Missing original B:2 crash observation")
    assert(old.attempt == 2 and old.stop == "Crash" and old.exit ~= 0 and
        old.stopDiagnostics.verdict == "crash-exit" and old.stopDiagnostics.epoch == old.baselineEpoch and
        mark.pid == old.pid and mark.capture == old.capture and mark.code == old.exit and mark.exitSha256 == old.exitSha256 and
        mark.hostPid == host.pid and mark.hostCapture == host.capture and
        src.positive(mark.bytes) and mark.bytes <= #raw,"Different B:2 exit or Host")
    local prefix = raw:sub(1,mark.bytes)
    local tick,line = latest(prefix,data)
    assert(src.digest(prefix) == mark.sha256 and tick == mark.tick and line == mark.line and
        journal.commits[tick].sequence == line-1 and tick >= phases["b-holds-before-crash"].tick and tick < limit,
        "Observed B:2 crash differs from the closed Host journal or stop window")
    local phase = phases["b-crash-away"]
    local selector = plan.Signals["b-crash-away"].RequiresPeerExpiry
    local first = assert(journal.admissions[roles.B.baselineEpoch])
    local admitted = assert(journal.admissions[old.baselineEpoch])
    local retired = assert(journal.retired[old.baselineEpoch])
    local fresh = assert(journal.admissions[roles.BCrash.baselineEpoch])
    assert(selector.ProcessRole == old.role and selector.Attempt == old.attempt and selector.Player == "B" and
        selector.TimeoutSeconds == 10 and selector.BeforeTick < phase.tick and
        first.player == admitted.player and first.peer ~= admitted.peer and first.sequence < admitted.sequence and
        admitted.peer == retired.peer and admitted.player == retired.player and admitted.sequence < retired.sequence and
        retired.reason == "timeout" and retired.timeoutSeconds == selector.TimeoutSeconds and
        retired.idleMilliseconds >= 10000 and retired.tick > tick and retired.tick < selector.BeforeTick and
        fresh.player == retired.player and fresh.peer ~= retired.peer and fresh.sequence > retired.sequence,
        "Missing original B:2 timeout or fresh admission")
    assert(old.crashObservedTick == nil or old.crashObservedTick == tick,"Conflicting B:2 crash observation")
    old.crashObservedTick = tick
    phase.peerRetirement = {role=old.role,attempt=old.attempt,process=old.identity,crashObservedTick=tick,
        admissionSequence=admitted.sequence,firstAdmissionSequence=first.sequence,firstEpoch=first.epoch,
        beforeTick=selector.BeforeTick,peer=retired.peer,player=retired.player,epoch=retired.epoch,
        sequence=retired.sequence,tick=retired.tick,timeoutSeconds=retired.timeoutSeconds,
        idleMilliseconds=retired.idleMilliseconds,reason=retired.reason}
end

function publish(root,joined,roles,closed,retained,plan,data)
    local function read(leaf)
        local raw = src.read(src.basename(path.join(root,"logs"),leaf),assert(joined.logSha256[leaf]),false,67108864)
        assert(raw:sub(-1) == "\n","Partial original Full observation")
        return raw
    end
    local host = roles.Host
    local raw = read(host.authority)
    local journal = src.journal(raw,data,joined.sessionId,host.identity,plan.FullDisplay ~= nil)
    if plan.D29Exercise == "FullDisplay" then
        local full = import("plan.full",{rootdir=gameplay,anonymous=true})
        local state = {launcher=joined,plan=plan,paths={Plan=path.join(root,"materialized-plan.json")},
            records=roles,files={},data=data,journal=journal}
        local application = assert(joined.fullDisplayApplication,"Missing closed Full application")
        joined.fullDisplayApplication,joined.fullDisplayApplicationPins =
            full.read_closed_application(state,application,joined.fullDisplayApplicationPins)
    elseif plan.D29Exercise == "AddonDenial" then
        local null = import("core.base.json",{anonymous=true}).purenull
        assert((joined.fullDisplayApplication == nil or joined.fullDisplayApplication == null) and
            (joined.fullDisplayApplicationPins == nil or joined.fullDisplayApplicationPins == null),
            "AddonDenial cannot supply a Full display application")
        for _,row in ipairs(journal.rows) do
            assert(row.kind ~= "viewerDisplaySettings","Unexpected native display application during AddonDenial")
        end
        joined.fullDisplayApplication,joined.fullDisplayApplicationPins = nil,nil
    end
    local lines,phases = {[host.authority]=src.lines(raw)},{}
    for _,row in ipairs(joined.phases) do phases[row.signal]=row end
    barriers(root,joined,roles,retained.phases,data)
    local limit,last,count = nil,0,0
    for _,step in ipairs(plan.Steps) do
        if step.Action == "Stop" and step.Role == "BClean" and step.Mode == "Crash" then
            limit = step.BeforeTick
        elseif step.Action == "Wait" and step.Signal ~= "host-ready" then
            local name = step.Signal
            local signal,r = plan.Signals[name],assert(phases[name],"Missing original Full checkpoint "..name)
            local sample,original = retained.phases[name],closed.phases[name]
            local role = roles[step.Role]
            local leaf = role == host and host.authority or role.log
            assert(signal.SourceRole == role.role and r.role == role.role and r.attempt == role.attempt and
                r.process == role.identity and r.log == leaf and original.originalRef == sample.originalRef and
                original.originalRaw == sample.originalRaw and r.tick == original.tick and r.tick > last,
                "Unbound original Full checkpoint "..name)
            lines[leaf] = lines[leaf] or src.lines(read(leaf))
            assert(lines[leaf][r.line] == sample.originalRaw and journal.commits[r.tick],
                "Different original Full source line "..name)
            if signal.Kind == "FirstBaseline" then
                assert(role ~= host and signal.Attempt == role.attempt and sample.baseline == true and
                    r.tick <= signal.ByTick,"Different original first baseline "..name)
            else
                assert((signal.Kind == "ConfirmedTick" or signal.Kind == "ConfirmedTickAfterPeerExpiry") and
                    r.tick == signal.Tick,"Different original Full tick "..name)
            end
            if role == host then
                local commit = journal.commits[r.tick]
                assert(sample.kind == "laneCommit" and sample.sequence == r.line-1 and
                    commit.sequence == sample.sequence,"Different original Host commit "..name)
            else
                local epoch,tick = sample.originalRaw:match("^client_observation local_us=%d+ epoch=(%d+) tick=(%d+) ")
                assert(sample.process == role.identity and sample.line == r.line and epoch == sample.epoch and
                    r.epoch == role.baselineEpoch and tonumber(tick) == r.tick,"Different original client checkpoint "..name)
            end
            count,last = count+1,r.tick
        end
    end
    assert(count == 25 and limit and host.barriers["b-crash-away"] and host.barriers["fresh-worker-control"],
        "Incomplete original Full checkpoint inventory")
    retirement(roles,phases,plan,journal,raw,limit,data)
end
