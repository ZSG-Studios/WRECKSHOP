-- Passive launcher samples only. The existing supervisor owns all handles,
-- terminal verdicts and live probes. Resolve public identities only at closure.
local json = import("core.base.json",{anonymous=true})

function begin(proof)
    assert(proof=="crash-rejoin-inside-timeout" or proof=="crash-rejoin-moving-owner" or proof=="concurrent-same-player")
    return {ProofId=proof, Clock="launcher-stopwatch", TicksPerSecond=1000,
        Events=json.mark_as_array({}), Rows=json.mark_as_array({})}
end

local function append(rows,kind,child)
    local row={Order=#rows+1,Kind=kind,At=os.mclock(),Role=child.role,Attempt=child.attempt,
        Pid=child.pid,Capture=child.capture}
    table.insert(rows,row)
    return row
end

function event(state,kind,child,signal,mode,sha)
    local row=append(state.Events,kind,child)
    row.Signal,row.Mode,row.Sha256=signal,mode,sha
end

function sample(state,kind,child,exited,sha)
    local row=append(state.Rows,kind,child)
    row.HasExited,row.Sha256=exited,sha
end

local function instance(process)
    return {Role=process.role,Attempt=process.attempt,Pid=process.pid,
        Process=process.identity,StartedAt=process.startedAt}
end

local function owner(row,records)
    local process=assert(records[row.Role],"Missing observed role")
    assert(process.role==row.Role and process.attempt==row.Attempt and process.pid==row.Pid and
        type(row.Capture)=="string" and process.capture==row.Capture,"Rejoin launcher instance changed")
    return process
end

local function exact(n)
    return type(n)=="number" and n>=0 and n<=9007199254740991 and n%1==0
end

-- Public prefix only. Retain the original arrays by reference so a failed
-- supervisor can publish the last observed boundary without invoking project.
function prefix(state)
    return {ProofId=state.ProofId,Clock=state.Clock,TicksPerSecond=state.TicksPerSecond,
        Events=state.Events,Rows=state.Rows}
end

-- Confirmation runs inside process.start. These millisecond brackets may
-- coincide, unlike the strictly ordered lifetime witnesses in project().
function acquisition(state,child,timing,terminal)
    assert(child.role=="BClean" and child.attempt==2 and timing.role==child.role and
        timing.attempt==child.attempt and timing.capture==child.capture and timing.pid==child.pid and
        timing.runningSha256==child.runningSha256 and timing.clock==state.Clock and
        timing.ticksPerSecond==state.TicksPerSecond,"different replacement acquisition")
    local launcher={clock=timing.clock,ticksPerSecond=timing.ticksPerSecond}
    local previous=0
    for _,key in ipairs({"requestEntered","requestReturned","startEntered","confirmEntered",
            "confirmReturned","startReturned","runningObserved","startConfirmed"}) do
        local at=timing[key]
        assert(exact(at) and at>=previous,"missing or reversed replacement boundary "..key)
        launcher[key],previous=at,at
    end
    local events=json.mark_as_array({})
    previous=0
    for i,event in ipairs(state.Events) do
        assert(event.Order==i and exact(event.At) and event.At>=previous,"unordered rejoin callbacks")
        previous=event.At
        if event.Kind=="start" and event.Role=="BClean" then
            assert(not launcher.started and event.At>=launcher.startConfirmed,"invalid replacement start callback")
            launcher.started=event.At
        elseif event.Signal=="original-holds-after-entry" then
            assert(event.At<=launcher.requestEntered,"replacement request preceded original hold")
        end
        events[i]=event
    end
    assert(launcher.started,"missing replacement start callback")
    launcher.events=events
    if state.ProofId=="crash-rejoin-inside-timeout" or state.ProofId=="crash-rejoin-moving-owner" then
        assert(state.Rows[1].At<=launcher.requestEntered and state.Rows[2].At>=launcher.requestReturned and
            state.Rows[2].At<=launcher.startEntered,"crash observations disagree with replacement acquisition")
    end

    local native=timing.supervisor
    local status=terminal.capture_status
    assert(terminal.schema==1 and terminal.pid==child.pid and terminal.code==child.exit and
        status.final==true and status.capture==child.capture and status.pid==child.pid and
        native.source=="terminal.json" and native.clock=="supervisor-instant" and status.clock==native.clock and
        native.capture==child.capture and native.pid==child.pid and exact(native.startBeginNs) and
        exact(native.startEndNs) and native.startBeginNs<=native.startEndNs and
        native.startBeginNs==status.native_start_begin_ns and native.startEndNs==status.native_start_end_ns,
        "replacement supervisor timing differs from terminal")
    local streams={}
    for _,stream in ipairs(status.streams) do
        local name=stream.name
        local first=stream.first_read_ns
        assert((name=="stdout" or name=="stderr") and not streams[name] and exact(stream.bytes) and
            first==native[name.."FirstReadNs"],"different replacement stream")
        -- Readers start before Tree::start returns. No ordering against
        -- startEndNs and no inference of header, baseline or publish time.
        assert(first==nil or (exact(first) and first>=native.startBeginNs and stream.bytes>0),
            "invalid replacement first read")
        streams[name]={bytes=stream.bytes,firstReadNs=first,firstReadObserved=first~=nil}
    end
    assert(streams.stdout and streams.stderr,"missing replacement stream")
    return {Process=child.identity,Pid=child.pid,Capture=child.capture,Attempt=child.attempt,
        RunningSha256=child.runningSha256,TerminalSha256=child.terminal_sha256:upper(),Launcher=launcher,
        Supervisor={clock=native.clock,startBeginNs=native.startBeginNs,startEndNs=native.startEndNs,streams=streams}}
end

function project(state,proof,run,session,records,frame,frameSha256)
    local crash=proof=="crash-rejoin-inside-timeout" or proof=="crash-rejoin-moving-owner"
    assert((crash or proof=="concurrent-same-player") and state.ProofId==proof and
        state.Clock=="launcher-stopwatch" and state.TicksPerSecond==1000,"Wrong rejoin observer")
    local old,new=records.B,records.BClean
    assert(old.capture~=new.capture and old.identity~=new.identity and old.attempt==1 and new.attempt==2)
    if crash then
        assert(old.stop=="Crash" and old.stopDiagnostics.verdict=="crash-exit" and old.exit~=0)
    else
        assert(old.pid~=new.pid and state.BeforeReplacementLive==true and
            type(state.BeforeCleanupLive)=="boolean" and old.stop==(state.BeforeCleanupLive and "Clean" or "ObservedExit"),
            "Original live probes differ from recorded stop")
    end
    for _,row in ipairs(state.Events) do owner(row,records) end
    local expected=crash and {"OriginalExited","ReplacementStarting","FrameJoined"} or {"FrameJoined","OriginalLive"}
    assert(#state.Rows==#expected,"Incomplete process observation")
    local rows=json.mark_as_array({})
    local previous=0
    for i,kind in ipairs(expected) do
        local source=state.Rows[i]
        local process=owner(source,records)
        assert(source.Order==i and source.Kind==kind and source.At>previous and source.At%1==0,
            "Ambiguous launcher sample order")
        previous=source.At
        local row={Order=i,Kind=kind,At=source.At,Process=process.identity}
        if kind=="FrameJoined" then
            assert(process==new and frame.Process==new.identity and frame.Attempt==new.attempt and
                type(frameSha256)=="string" and #frameSha256==64 and source.Sha256==frameSha256 and
                new.barriers["replacement-attempt"]==frameSha256,"Replacement frame barrier changed")
            for _,key in ipairs({"EvidenceId","Epoch","BaselineTick","Tick","Frame","BaselineLine","ExtractionLine","ReadbackLine"}) do
                row[key]=assert(frame[key],"Incomplete replacement frame")
            end
        else
            assert(process==old)
            if kind~="ReplacementStarting" then
                assert(source.HasExited==crash,"Contradictory original lifetime")
                if crash then
                    assert(type(source.Sha256)=="string" and source.Sha256==old.exitSha256,
                        "Original supervisor exit differs")
                    if proof=="crash-rejoin-moving-owner" then
                        row.Role,row.Attempt,row.Pid,row.EvidenceId=source.Role,source.Attempt,source.Pid,source.Sha256
                    end
                end
                row.HasExited=source.HasExited
            end
        end
        table.insert(rows,row)
    end
    return {SchemaVersion=1,ProofId=proof,RunId=run,SessionId=session,HostProcess=records.Host.identity,
        Clock=state.Clock,TicksPerSecond=state.TicksPerSecond,Original=instance(old),Replacement=instance(new),Rows=rows}
end
