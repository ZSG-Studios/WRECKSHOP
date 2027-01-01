local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
-- The caller pins the launcher, observer, collection and public source bytes.
-- Reconstruct the process relationship from those independent sources.
local function integer(n)
    return type(n) == "number" and n%1 == 0 and
           (math.abs(n) <= 9007199254740991 or (math.type and math.type(n) == "integer"))
end

local function positive(n)
    return identity.wide(n) or (integer(n) and n > 0)
end

local function text(value)
    return type(value) == "string" and #value > 0
end

-- A counter one quantum away cannot establish cross-thread order. Keep
-- integer precision across decimal carries even on double-only Lua hosts.
local function separated(first,last)
    local digits=identity.decimal(first)
    local stem,nines=digits:match("^(.-)(9*)$")
    local nextValue=(stem=="" and "1" or stem:sub(1,-2)..tostring(tonumber(stem:sub(-1))+1))
        ..string.rep("0",#nines)
    local bound=identity.decimal(last)
    return #nextValue<#bound or (#nextValue==#bound and nextValue<bound)
end

local function original_exit(row,exit,old,commit,anchor,held)
    assert(row.Kind=="OriginalExited" and row.HasExited==true and row.Process==old.identity
        and row.Role=="B" and row.Attempt==1 and row.Pid==old.pid and old.exitSha256==row.EvidenceId
        and exit.schema==1 and exit.capture==old.capture and exit.pid==old.pid
        and exit.code==old.exit and exit.code~=0 and text(exit.birthId) and text(exit.exitTime)
        and exit.birthId==old.birthId and exit.exitTime==old.exitTime
        and exit.startedAt==old.startedAt and exit.exitedAt==old.exitedAt,
        held and "B-held exit differs from original supervisor" or "moving-owner exit differs from original supervisor")
    assert(commit and commit.kind=="laneCommit" and commit.tick==anchor+150
        and positive(exit.exitObservedQpc) and positive(exit.exitQpcHz)
        and positive(commit.preApplyQpc) and positive(commit.preApplyQpcHz)
        and old.exitObservedQpc==exit.exitObservedQpc and old.exitQpcHz==exit.exitQpcHz
        and row.exitObservedQpc==exit.exitObservedQpc and row.exitQpcHz==exit.exitQpcHz
        and exit.exitQpcHz==commit.preApplyQpcHz and separated(exit.exitObservedQpc,commit.preApplyQpc),
        held and "original B exit not independently ordered before +150" or
        "original B exit not independently ordered before moving-owner application")
end

function moving_exit(row,exit,old,commit,anchor)
    original_exit(row,exit,old,commit,anchor,false)
end

-- Replacement can arrive after +150. Use the original supervisor observation
-- and that exact tick in the independently pinned Host journal instead.
function held_exit(observer,old,collection,exit,journal,pin)
    local row=observer.Rows[1]
    local header=journal and journal.header
    assert(header and header.kind=="authorityCapture" and header.schemaVersion==1
        and header.process==collection.HostProcess and observer.HostProcess==header.process
        and header.runId==observer.SessionId and header.sessionId==observer.SessionId
        and observer.RunId==collection.RunId and observer.ProofId=="crash-rejoin-inside-timeout"
        and observer.ProofId==collection.ProofId,"B-held exit and Host journal differ")
    assert(type(exit)=="table" and text(pin) and #pin==64 and pin:match("^[A-F0-9]+$")
        and row and row.Order==1 and row.EvidenceId==pin and old.role=="B" and old.attempt==1
        and old.closed==true and old.stop=="Crash" and old.code==old.exit and old.cleanup_failed==false
        and old.substep=="complete" and text(old.capture),"missing closed original B exit")
    local commit=journal.commits[collection.AnchorTick+150]
    assert(commit and positive(commit.sequence) and journal.rows[commit.sequence]==commit
        and commit.snapshotStatus=="observed","missing original +150 commit")
    original_exit(row,exit,old,commit,collection.AnchorTick,true)
    return {Exit=exit.exitObservedQpc,Frequency=exit.exitQpcHz,ExitSha256=pin,
        BeforeApply=commit.preApplyQpc,Commit=commit.sequence}
end

local function utc(value)
    assert(text(value), "Missing process timestamp")
    local y,m,d,h,minute,second = value:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)T(%d%d):(%d%d):(%d%d)%.%d%d%d%d%d%d%dZ$")
    assert(y,"Expected a round-trip UTC process timestamp")
    y,m,d = tonumber(y),tonumber(m),tonumber(d)
    local leap = y%4 == 0 and (y%100 ~= 0 or y%400 == 0)
    local days = {31,leap and 29 or 28,31,30,31,30,31,31,30,31,30,31}
    assert(y > 0 and days[m] and d >= 1 and d <= days[m] and tonumber(h) < 24
        and tonumber(minute) < 60 and tonumber(second) < 60, "Invalid UTC process timestamp")
    return value
end

local function capture(rows, session, process, crashed)
    local header, footer = rows[1], rows[#rows]
    assert(header and header.kind == "capture" and header.schemaVersion == 1 and header.role == "client"
        and header.process == process and header.runId == session and header.sessionId == session,
        "Public client capture identity differs")
    -- A deliberate kill may leave a diagnostic prefix. It cannot establish a
    -- complete capture. The crash needs its own launcher and observer evidence.
    local last = #rows
    if footer.kind == "end" then
        assert(footer.attempted == #rows-2 and footer.written == footer.attempted and footer.droppedRecords == 0,
               "Unreconciled client diagnostic footer")
        last = last-1
    else assert(crashed, "Missing client diagnostic footer") end
    for i=2,last do
        local row = rows[i]
        assert(text(row.kind) and row.kind ~= "capture" and row.kind ~= "end" and row.sequence == i-1,
               "Unordered public client capture")
    end
end

local function baseline(lines, record, passive_tick)
    local first, view, ticks, previous = nil, nil, {}, -1
    local passive_snapshot
    for index,line in ipairs(lines) do
        assert(type(line) == "string" and not line:find("[\r\n%z]"), "Invalid client log line")
        if line:find("client_observation ",1,true) == 1 then
            local ep,t,body,owner,initial = line:match("^client_observation local_us=%d+ epoch=(%d+) tick=(%d+) " ..
                "body_id=(%d+) position_mm=%[%-?%d+, %-?%d+, %-?%d+%] owner=(%S+) revision=%d+ contacts=%d+ baseline=(%a+)$")
            local epoch, tick = tonumber(ep), tonumber(t)
            assert(positive(epoch) and epoch == record.baselineEpoch and integer(tick) and tick > previous
                and (owner == "None" or owner:match("^Some%(%d+%)$")) and initial == tostring(first == nil),
                "Malformed, repeated or unordered client baseline or snapshot")
            if not first then first = {epoch=epoch, tick=tick, line=index} end
            if tick == passive_tick then passive_snapshot = {epoch=epoch, tick=tick, line=index} end
            ticks[tick], previous = body, tick
        elseif line:find("client_view ",1,true) == 1 then
            local ep,t,body = line:match("^client_view phase=movement local_us=%d+ epoch=(%d+) tick=(%d+) body_id=(%d+)$")
            assert(ep and not view, "Malformed or repeated movement view")
            view = {epoch=tonumber(ep),tick=tonumber(t),body=body}
        elseif line:find("client_cue ",1,true) == 1 then
            local ep,t = line:match("^client_cue local_us=%d+ epoch=(%d+) tick=(%d+) id=%d+$")
            assert(ep and first and tonumber(ep) == first.epoch and tonumber(t) <= previous, "Unconfirmed client cue")
        elseif line:find("client_input ",1,true) == 1 then
            assert(not passive_tick, "Concurrent observer A submitted movement input")
            local ep,t,action = line:match("^client_input local_us=%d+ epoch=(%d+) sequence=%d+ " ..
                "confirmed_tick=(%d+) target_tick=%d+ action=(%a+)$")
            assert(ep and first and tonumber(ep) == first.epoch and tonumber(t) == previous and
                (action == "take" or action == "release" or action == "left" or action == "right" or action == "neutral"),
                "Input lacks its latest preceding client confirmation")
        end
    end
    assert(first and view and view.epoch == first.epoch and ticks[view.tick] == view.body,
           "Missing client baseline or movement view confirmation")
    assert(not passive_tick or passive_snapshot, "Missing concurrent observer A final snapshot")
    return first, passive_snapshot
end

local function presentation(lines, record, first, original)
    local extracts, readback = {}, nil
    for index,line in ipairs(lines) do
        local frame,epoch,tick,width,height = line:match("^client_render_extraction bevy_frame=(%d+) " ..
            "screen=Movement epoch=Some%((%d+)%) confirmed_tick=Some%((%d+)%) owner=%S+ cue_id=%S+ " ..
            "viewport=Some%(%[([1-9]%d*), ([1-9]%d*)%]%) camera_m=Some%(%[[^%]]+%]%) " ..
            "camera_xyzw=Some%(%[[^%]]+%]%) visible_body_m=Some%(%[[^%]]+%]%) ")
        if frame then
            assert(not extracts[frame], "Repeated replacement extraction frame")
            extracts[frame] = {epoch=tonumber(epoch),tick=tonumber(tick),width=width,height=height,line=index}
        elseif line:find("client_frame_readback kind=movement ",1,true) == 1 then
            local id,t,cue,w,h = line:match('^client_frame_readback kind=movement screen=Movement bevy_frame=(%d+) ' ..
                'confirmed_tick=Some%((%d+)%) cue_id=(%S+) width=([1-9]%d*) height=([1-9]%d*) path="[^"]+[/\\]movement%.png"$')
            assert(not readback and id and (cue == "None" or cue:match("^Some%(%d+%)$")),
                   "Malformed or repeated movement readback")
            readback = {frame=id,tick=tonumber(t),width=w,height=h,line=index}
        end
    end
    local sample = readback and extracts[readback.frame]
    assert(sample and positive(tonumber(readback.frame)) and first.epoch > original.epoch and sample.epoch == first.epoch
        and sample.tick >= first.tick and sample.tick == readback.tick and sample.width == readback.width
        and sample.height == readback.height and sample.line > first.line and sample.line < readback.line,
        "Replacement frame does not match its extraction and first baseline")
    return {Process=record.identity, Attempt=record.attempt, Epoch=first.epoch, BaselineTick=first.tick,
        EvidenceId="replacement-frame-" .. readback.frame .. "-line-" .. readback.line, Frame=tonumber(readback.frame),
        Tick=sample.tick, BaselineLine=first.line, ExtractionLine=sample.line, ReadbackLine=readback.line}
end

local function witness(observer, old, new, frame, crash)
    for _,pair in ipairs({{observer.Original,old},{observer.Replacement,new}}) do
        local sample, process = pair[1], pair[2]
        assert(sample and sample.Role == process.role and sample.Attempt == process.attempt
            and sample.Process == process.identity and sample.Pid == process.pid and sample.StartedAt == process.startedAt,
            "Observed client process instance differs")
    end
    local expected = crash and {"OriginalExited","ReplacementStarting","FrameJoined"} or {"FrameJoined","OriginalLive"}
    assert(#observer.Rows == #expected, "Missing or extra original process observations")
    local previous = 0
    for index,kind in ipairs(expected) do
        local row = observer.Rows[index]
        assert(row.Order == index and row.Kind == kind and positive(row.At) and row.At > previous,
            "Invalid launcher observation order")
        previous = row.At
        if kind == "FrameJoined" then
            assert(row.Process == new.identity and row.EvidenceId == frame.EvidenceId,
                   "Replacement frame origin differs")
            for _,key in ipairs({"Epoch","BaselineTick","Tick","Frame","BaselineLine","ExtractionLine","ReadbackLine"}) do
                assert(positive(row[key]) and row[key] == frame[key], "Replacement frame witness differs at " .. key)
            end
        else
            assert(row.Process == old.identity, "Wrong original process witness")
            if kind ~= "ReplacementStarting" then
                assert(type(row.HasExited) == "boolean" and row.HasExited == crash, "Missing original process lifetime")
            end
        end
    end
end

local function phase(collection, signal, process, tick, lines)
    local found
    for _,row in ipairs(collection.Phases) do
        if row.signal == signal then
            assert(not found, "Repeated client phase " .. signal)
            found = row
        end
    end
    assert(found and found.role == process.role and found.process == process.identity and found.attempt == process.attempt
        and found.epoch == process.baselineEpoch and found.tick == tick and found.log == process.log
        and positive(found.line) and lines[found.line], "Missing bound client phase " .. signal)
    local epoch, at = lines[found.line]:match("^client_observation local_us=%d+ epoch=(%d+) tick=(%d+) ")
    assert(tonumber(epoch) == found.epoch and tonumber(at) == tick, "Client phase does not cite its source")
    return found
end

function verify_exit(row,process,expected)
    assert(row.EvidenceId == "process-exit" and row.ExitCode == process.exit
        and row.ExitedAt == process.exitedAt and row.ExitKind == expected and process.stop == expected
        and (expected ~= "Clean" or process.exit == 0), "Exit and launcher disagree")
    return true
end

local function events(collection, records, logs, original, frame, crash, passive_a)
    local history, order = collection.Events, collection.Lifecycle
    local old, new = records.B, records.BClean
    local roles = {Host=records.Host, A=records.A, BOriginal=old, BReplacement=new}
    local index = 0
    local function consume(role, kind, signal)
        index = index+1
        local event, process = history[index], roles[role]
        assert(event and event.Kind == kind and event.Role == role and event.Order == index
            and event.Process == process.identity and event.Attempt == process.attempt and text(event.EvidenceId)
            and (not signal or event.Signal == signal), "Incorrect rejoin lifecycle event " .. index)
        return event
    end
    local function started(role, prefix)
        local row, process = consume(role,"Started"), roles[role]
        assert(row.Pid == process.pid and row.EvidenceId == "process-start" and row.StartedAt == process.startedAt
            and order[prefix.."StartOrder"] == row.Order and order[prefix.."Process"] == process.identity,
            "Client start and launcher disagree")
    end
    local function exited(role, expected)
        local row, process = consume(role,"Exited"), roles[role]
        verify_exit(row,process,expected)
        if role == "BOriginal" then
            assert(row.Order == order.OriginalExitOrder and row.ExitKind == order.OriginalExitKind,
                   "Original exit order differs")
        end
    end
    local function state(signal, expected)
        local row = consume("BOriginal","Barrier",signal)
        assert(row.State == expected and row.EvidenceId == "process-state", "Missing original process barrier")
    end
    local host = consume("Host","Started")
    assert(host.EvidenceId == "host-process" and host.Pid == records.Host.pid)
    consume("Host","Barrier","host-ready")
    local passive_snapshot
    if crash or passive_a then
        started("A","A")
        local a=records.A
        local firstA, snapshot=baseline(logs.A,a,passive_a and collection.AnchorTick+254 or nil)
        passive_snapshot=snapshot
        local signal="variant-a-first-baseline"
        local ready=consume("A","Barrier",signal)
        local observed=phase(collection,signal,a,firstA.tick,logs.A)
        assert(observed.line==firstA.line and firstA.tick<=collection.AnchorTick+93
            and ready.Tick==firstA.tick and ready.Epoch==firstA.epoch
            and ready.EvidenceId==a.log..":"..firstA.line,"Original A baseline differs")
    end
    started("BOriginal","Original")
    local hold = consume("BOriginal","Barrier","original-holds-after-entry")
    local first = phase(collection,"variant-original-first-baseline",old,original.tick,logs.B)
    local held = phase(collection,hold.Signal,old,collection.AnchorTick+94,logs.B)
    assert(first.line == original.line and first.tick < held.tick and hold.Tick == held.tick and hold.Epoch == old.baselineEpoch
        and hold.EvidenceId == held.log .. ":" .. held.line, "Original hold differs")
    if crash then
        assert(old.stopDiagnostics.verdict == "crash-exit" and old.exit ~= 0, "Missing deliberate original crash")
        exited("BOriginal","Crash")
        state("observed-crash-exit","Exited")
    else
        assert(old.pid ~= new.pid, "Concurrent clients share an OS process identifier")
        state("observed-original-still-live","Running")
    end
    started("BReplacement","Replacement")
    local presented = consume("BReplacement","Presented")
    assert(presented.EvidenceId == frame.EvidenceId and order.ReplacementAttemptOrder == presented.Order
        and type(presented.OriginalWasLive) == "boolean" and presented.OriginalWasLive == (not crash),
        "Presentation and original process lifetime disagree")
    local activation = consume("Host","Barrier",crash and "replacement-retired-old-peer-before-timeout"
        or "overlap-retired-old-generation")
    local base = consume("BReplacement","Barrier","replacement-first-baseline")
    local fresh = phase(collection,base.Signal,new,frame.BaselineTick,logs.BClean)
    local binding = collection.HostReplacement
    assert(binding.OriginalProcess == old.identity and binding.ReplacementProcess == new.identity
        and binding.HostProcess == records.Host.identity and binding.OriginalEpoch == old.baselineEpoch
        and binding.ReplacementEpoch == new.baselineEpoch and binding.ActivationSequence == activation.Sequence
        and binding.ActivationTick == activation.Tick and binding.EvidenceId == activation.EvidenceId,
        "Host replacement and event differ")
    assert(fresh.line == frame.BaselineLine and base.EvidenceId == fresh.log .. ":" .. fresh.line
        and positive(activation.Sequence) and positive(activation.Tick) and activation.Tick >= hold.Tick
        and activation.Tick <= frame.BaselineTick and base.Tick == frame.BaselineTick
        and base.Tick <= collection.AnchorTick+210 and base.Epoch == frame.Epoch,
        "Replacement activation and first baseline disagree")
    local final = consume(crash and "BReplacement" or "Host","Barrier",
                          crash and "replacement-moves-once" or "single-generation-effect")
    assert(final.Tick == collection.AnchorTick+254, "Replacement final observation tick differs")
    local recipient = phase(collection,crash and final.Signal or "variant-replacement-final-recipient",new,final.Tick,logs.BClean)
    if crash then assert(final.EvidenceId == recipient.log .. ":" .. recipient.line) end
    if not crash then
        if order.OriginalExitKind == "ObservedExit" then
            exited("BOriginal","ObservedExit")
            state("original-stop-state","Exited")
        else
            state("original-stop-state","Running")
            exited("BOriginal","Clean")
        end
    end
    exited("BReplacement","Clean")
    if crash or passive_a then exited("A","Clean") end
    exited("Host","Clean")
    assert(index == #history, "Unexpected events after Host exit")
    return passive_snapshot
end

function verify(proof, observer, records, logs, captures, collection, originalExit, journal, exitPin, passive_a)
    local crash = proof == "crash-rejoin-inside-timeout" or proof == "crash-rejoin-moving-owner"
    local host, old, new = records.Host, records.B, records.BClean
    assert((crash or proof == "concurrent-same-player") and collection.SchemaVersion == 1
        and collection.CollectionComplete == true and collection.ProofId == proof and text(collection.RunId)
        and positive(collection.AnchorTick) and collection.HostProcess == host.identity, "Wrong closed rejoin collection")
    assert(observer.SchemaVersion == 1 and observer.ProofId == proof and observer.RunId == collection.RunId
        and positive(observer.SessionId) and observer.HostProcess == host.identity and observer.Clock == "launcher-stopwatch"
        and positive(observer.TicksPerSecond) and text(collection.ObserverSha256) and #collection.ObserverSha256 == 64
        and collection.ObserverSha256:match("^[A-F0-9]+$"), "Missing pinned launcher observer")
    assert(passive_a == nil or (passive_a == true and proof == "concurrent-same-player"),
           "Unexpected passive concurrent A selection")
    local has_a = crash or passive_a == true
    assert((records.A~=nil)==has_a,"Wrong original A setup")
    for _,name in ipairs(has_a and {"Host","A","B","BClean"} or {"Host","B","BClean"}) do
        local p = records[name]
        assert(p.role == name and p.attempt == (name == "BClean" and 2 or 1) and positive(p.identity)
            and positive(p.pid) and integer(p.exit) and utc(p.startedAt) <= utc(p.exitedAt), "Invalid process " .. name)
    end
    local matched = {}
    for _,entry in ipairs(collection.Processes) do
        local record = records[entry.role]
        assert(record and not matched[entry.role], "Duplicate or unexpected collection process")
        matched[entry.role] = true
        for _,key in ipairs({"identity","attempt","pid","startedAt","exitedAt","exit","log","trace"}) do
            assert(entry[key] == record[key], "Collection process differs from launcher at " .. key)
        end
        if proof=="crash-rejoin-inside-timeout" and entry.role=="B" then
            for _,key in ipairs({"capture","closed","stop","code","cleanup_failed","substep","birthId",
                                 "exitTime","exitSha256","exitObservedQpc","exitQpcHz"}) do
                assert(entry[key]==record[key],"Collection B exit differs from launcher at "..key)
            end
        end
    end
    assert(matched.Host and matched.B and matched.BClean, "Missing closed process records")
    if has_a then
        local a=records.A
        assert(matched.A and a.exit==0 and a.stop=="Clean" and positive(a.baselineEpoch)
            and text(a.log) and text(a.trace),"Missing original A closure")
        for _,other in ipairs({host,old,new}) do
            assert(a.identity~=other.identity and a.pid~=other.pid and a.log~=other.log and a.trace~=other.trace,
                "Original A shares a process or source")
        end
        if passive_a then
            assert(a.baselineEpoch~=old.baselineEpoch and a.baselineEpoch~=new.baselineEpoch
                and text(a.capture) and a.capture~=host.capture and a.capture~=old.capture and a.capture~=new.capture
                and a.closed==true and a.cleanup_failed==false and a.substep=="complete"
                and a.postStopJobEmpty==true and a.outer==0,
                "Missing distinct original A terminal or capture")
        end
        capture(captures.A,observer.SessionId,a.identity,false)
    end
    assert(host.identity ~= old.identity and host.identity ~= new.identity and old.identity ~= new.identity
        and text(old.log) and text(new.log) and old.log ~= new.log and text(old.trace) and text(new.trace)
        and old.trace ~= new.trace and positive(old.baselineEpoch) and positive(new.baselineEpoch),
        "Rejoin sources are missing or shared")
    capture(captures.B,observer.SessionId,old.identity,crash)
    capture(captures.BClean,observer.SessionId,new.identity,false)
    local original = baseline(logs.B,old)
    local replacement = baseline(logs.BClean,new)
    local frame = presentation(logs.BClean,new,replacement,original)
    local passive_snapshot=events(collection,records,logs,original,frame,crash,passive_a)
    witness(observer,old,new,frame,crash)
    local timing
    if proof=="crash-rejoin-inside-timeout" then
        timing=held_exit(observer,old,collection,originalExit,journal,exitPin)
    end
    return collection.Lifecycle, frame, timing, passive_snapshot
end
