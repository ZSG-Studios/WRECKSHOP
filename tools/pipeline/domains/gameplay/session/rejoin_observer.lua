-- Passive launcher samples only. The existing supervisor owns all handles,
-- terminal verdicts and live probes. Resolve public identities only at closure.
local json = import("core.base.json",{anonymous=true})

function begin(proof)
    assert(proof=="crash-rejoin-inside-timeout" or proof=="concurrent-same-player")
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

function project(state,proof,run,session,records,frame,frameSha256)
    local crash=proof=="crash-rejoin-inside-timeout"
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
                end
                row.HasExited=source.HasExited
            end
        end
        table.insert(rows,row)
    end
    return {SchemaVersion=1,ProofId=proof,RunId=run,SessionId=session,HostProcess=records.Host.identity,
        Clock=state.Clock,TicksPerSecond=state.TicksPerSecond,Original=instance(old),Replacement=instance(new),Rows=rows}
end
