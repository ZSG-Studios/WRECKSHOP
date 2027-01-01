-- The enclosing reader verifies the result, launcher and plan hashes. The
-- launcher collection already binds native marker hashes to each role's
-- captured streams. The worker join also requires original lifetime evidence.
local identity=import("identity",{rootdir=os.scriptdir(),anonymous=true})
local paired=import("early_paired",{rootdir=os.scriptdir(),anonymous=true})
local roles={Host={image="server",stem="host"},A={image="client",stem="client-a"},B={image="client",stem="client-b"}}

-- The launcher holds the checked image from its check until the process exists.
-- That a mapped image cannot then be written or deleted is a Windows rule we
-- assume from Microsoft's documentation. No run of ours proves it.
local windowsRule="Assumed Windows rule, not proved by this run: a file mapped as a running executable "..
    "image cannot be written or deleted. Source: "..
    "https://learn.microsoft.com/en-us/windows-hardware/drivers/ifs/executable-images"

local function image_hold(row,src,data)
    local hold=row.imageHold
    assert(data.is_object(hold) and hold.status=="held","missing or refused original role image hold")
    assert(hold.sha256==row.checkedImageSha256 and hold.pid==row.pid,
        "role image hold names another image or process")
    -- acquiredMs is the holder answering, after the native PID exists, that it still holds.
    assert(src.positive(hold.sinceMs) and src.positive(row.imageCheckedMs) and src.positive(hold.acquiredMs) and
        hold.sinceMs<=row.imageCheckedMs and row.imageCheckedMs<=hold.acquiredMs,
        "role image hold does not cover check through acquisition")
end

local function utc(value)
    return type(value)=="string" and value:match("^%d%d%d%d%-%d%d%-%d%dT%d%d:%d%d:%d%d%.%d%d%d%d%d%d%dZ$")
end

function script_witness(text,expected,src)
    local found,consumed
    for index,line in ipairs(src.lines(text)) do
        consumed=consumed or line:find("client_input",1,true)==1
        if line:find("movement_script_loaded",1,true)==1 then
            assert(not consumed,"movement script witness follows original client input")
            local digest=line:match("^movement_script_loaded sha256=([0-9A-F]+)$")
            assert(expected and not found and src.pin(digest) and digest==expected,
                "unexpected, duplicate or mismatched original movement script witness")
            found={Line=index,Sha256=digest}
        end
    end
    assert(not expected or found,"missing original movement script witness")
    return found
end

function verify(s,src,stdout)
    local l,p,data=s.launcher,s.plan,s.data
    local pins=s.reviewedPins
    assert(l.result=="pass" and l.released==true,"EarlyMovement source is not a successful released collection")
    assert(l.command=="live-session" and l.host=="windows" and l.target=="windows" and l.arch=="x86_64" and
        l.collectionScope=="windows-live-early-movement" and p.SchemaVersion==1 and p.Mode=="EarlyMovement" and
        p.Subject==l.subject and p.Experience=="movement" and data.is_array(p.Steps) and
        data.is_array(l.processes) and #l.processes==3 and data.is_object(l.roleIdentities) and
        data.is_object(l.artifacts) and (p.ArtifactSha256==nil or data.is_object(p.ArtifactSha256)),
        "missing original EarlyMovement plan and closed role sources")
    assert(l.roleInputHold==nil,"original role input hold unavailable")
    assert(data.is_object(pins) and data.is_object(pins.ArtifactSha256) and
        type(pins.Commit)=="string" and #pins.Commit==40 and pins.Commit:match("^[0-9a-f]+$") and
        pins.SourceSha256==l.sourceSha256 and pins.StageManifestSha256==l.stageManifestSha256 and
        pins.CompactRolePublicationSha256==l.compactRolePublicationSha256 and
        (l.compactRolePublicationSha256==nil or src.pin(l.compactRolePublicationSha256)) and
        (p.Commit==nil or p.Commit==pins.Commit),"missing or conflicting original EarlyMovement pins")
    assert(src.pin(l.sourceSha256) and src.pin(l.stageManifestSha256) and src.pin(l.pinsSha256) and l.source and
        l.source.before and l.source.after and l.source.before.sha256==l.sourceSha256 and
        l.source.after.sha256==l.sourceSha256 and l.source.before.commit==pins.Commit and
        l.source.after.commit==pins.Commit,"missing matching EarlyMovement source and stage lineage")
    for _,kind in ipairs({"server","client","worker","module"}) do
        assert(src.pin(l.artifacts[kind]) and l.artifacts[kind]==pins.ArtifactSha256[kind] and
            (p.ArtifactSha256==nil or l.artifacts[kind]==p.ArtifactSha256[kind]),
            "EarlyMovement artifact pins differ from the original stage or materialized plan")
    end
    local starts={}
    for _,step in ipairs(p.Steps) do
        if step.Action=="Start" then
            assert(roles[step.Role] and not starts[step.Role] and
                (step.Role=="Host" and (step.Attempt==nil or step.Attempt==1) or step.Attempt==1),
                "unexpected EarlyMovement start in materialized plan")
            assert((step.Script==nil and step.ScriptSha256==nil) or
                (step.Role~="Host" and type(step.Script)=="string" and #step.Script>0 and src.pin(step.ScriptSha256)),
                "invalid EarlyMovement plan script pin")
            starts[step.Role]=step
        end
    end
    assert(starts.A and src.pin(starts.A.ScriptSha256),"missing original scripted EarlyMovement A plan")
    local readiness=paired.begin(s,src)
    local observed,pids,captures,identities={},{},{},{}
    for _,row in ipairs(l.processes) do
        local role=row.role
        local shape,start=roles[role],starts[role]
        assert(shape and start and not observed[role] and row.attempt==1 and
            row.directory==role and row.closed==true and row.cleanup_failed==false and row.substep=="complete" and
            row.stop=="Clean" and row.exit==0 and row.code==0 and row.outer==0 and
            utc(row.startedAt) and utc(row.exitedAt) and row.startedAt<row.exitedAt and
            src.positive(row.identity) and row.identity==l.roleIdentities[role] and not identities[row.identity] and
            src.positive(row.pid) and not pids[row.pid] and type(row.capture)=="string" and
            row.capture:match("^[0-9a-f]+$") and #row.capture==32 and not captures[row.capture] and
            src.pin(row.runningSha256) and src.pin(row.exitSha256) and type(row.terminal_sha256)=="string" and
            src.pin(row.terminal_sha256:upper()) and data.is_array(row.streams) and #row.streams==2 and
            row.checkedImageSha256==l.artifacts[shape.image] and row.checkedScriptSha256==start.ScriptSha256,
            "EarlyMovement checked bytes do not match the original closed attempt")
        assert(row.checkedRole==row.role,"missing or mismatched EarlyMovement checked role")
        assert(row.checkedAttempt==row.attempt,"missing or mismatched EarlyMovement checked attempt")
        image_hold(row,src,data)
        identities[row.identity],pids[row.pid],captures[row.capture]=true,true,true
        for index,stream in ipairs({"stdout","stderr"}) do
            local capture=row.streams[index]
            assert(capture.name==stream and capture.state=="closed" and (capture.bytes==0 or src.positive(capture.bytes)),
                "incomplete original EarlyMovement stream capture")
        end
        assert(row.log==shape.stem..".log" and row.stderr==shape.stem..".stderr.log" and
            src.pin(row.stdoutSha256) and s.logSha256[row.log]==row.stdoutSha256 and
            src.pin(row.stderrSha256) and s.logSha256[row.stderr]==row.stderrSha256,
            "EarlyMovement captured log differs from original attempt")
        local witness
        if role~="Host" then
            local text,bytes=stdout(row.log)
            assert(bytes==row.streams[1].bytes,"EarlyMovement original stdout extent differs")
            witness=script_witness(text,start.ScriptSha256,src)
            if readiness then paired.client(s,src,row,text,stdout) end
        end
        observed[role]={Attempt=row.attempt,Process=row.identity,Pid=row.pid,Capture=row.capture,
            StdoutSha256=row.stdoutSha256,TerminalSha256=row.terminal_sha256:upper(),
            CheckedRole=row.checkedRole,CheckedAttempt=row.checkedAttempt,CheckedImageSha256=row.checkedImageSha256,
            CheckedScriptSha256=row.checkedScriptSha256,ScriptWitness=witness}
        s.records[role]=row
    end
    return {Mode=l.mode,RunId=l.runId,SessionId=l.sessionId,PairedReadiness=readiness,
        EvidenceLayer="early-movement-checked-input-observations",
        LauncherSha256=s.pins.Launcher,ResultSha256=s.pins.Receipt,PlanSha256=s.pins.Plan,Roles=observed,
        SourceSha256=l.sourceSha256,StageManifestSha256=l.stageManifestSha256,PinsSha256=l.pinsSha256,
        ImageEvidence="checked-launch-path",ImageAssumption=windowsRule,GameplayVerdict="not-reviewed"}
end

local function decimal_id(value)
    return type(value)=="string" and value:match("^[1-9]%d*$") and
        (#value<20 or (#value==20 and value<="18446744073709551615"))
end

local function put_once(index,key,row)
    assert(key and not index[key],"duplicate EarlyMovement Host worker observation")
    index[key]=row
end

local faults={module=true,trap=true,fuel=true,deadline=true,refused=true,internal=true}

function worker_loaded(s,j,src,read_worker)
    if s.paired then paired.authority(s,j,src) end
    local workers,ready,stops,exchanges,validated={},{},{},{},{}
    local module=s.launcher.artifacts.module
    assert(src.pin(module) and s.data.is_array(s.launcher.workers) and #s.launcher.workers>0,
        "missing original EarlyMovement worker lifetime")
    for _,w in ipairs(s.launcher.workers) do
        assert(src.positive(w.incarnation) and not workers[w.incarnation] and
            w.hostPid==s.records.Host.pid and w.stop=="Clean" and w.exit==0,
            "wrong EarlyMovement worker lifetime")
        workers[w.incarnation]=w
        exchanges[w.incarnation]={}
        validated[w.incarnation]={}
    end
    for _,row in ipairs(j.rows) do
        local inc=row.incarnation
        if row.kind=="workerReady" or row.kind=="workerShutdown" or (row.kind=="worker" and row.outcome=="reply") then
            assert(workers[inc] and row.workerPid==workers[inc].pid,"foreign EarlyMovement Host worker identity")
            if row.kind=="workerReady" then put_once(ready,inc,row)
            elseif row.kind=="workerShutdown" then put_once(stops,inc,row)
            else
                assert(src.positive(row.requestId),"missing original worker request identity")
                put_once(exchanges[inc],identity.decimal(row.requestId),row)
            end
        elseif row.kind=="validatedWorkerReply" then
            assert(workers[inc] and src.positive(row.requestId),"foreign EarlyMovement worker validation")
            put_once(validated[inc],identity.decimal(row.requestId),row)
        end
    end
    local observed=s.data.array()
    for _,w in ipairs(s.launcher.workers) do
        local inc=w.incarnation
        local loaded,stop=ready[inc],stops[inc]
        assert(loaded and stop and stop.clean==true and loaded.sequence<stop.sequence and
            decimal_id(loaded.instanceId) and loaded.loadedModuleSha256==module,
            "missing or mismatched accepted EarlyMovement module load")
        local leaf=inc==1 and "worker.log" or "worker.log.incarnation-"..identity.decimal(inc)
        local records=src.rows(read_worker(leaf),s.data)
        local footer=table.remove(records)
        assert(footer and footer.kind=="worker_footer" and footer.schemaVersion==1 and footer.pid==w.pid and
            footer.incarnation==inc and footer.complete==true and footer.droppedRecords==0 and
            footer.attemptedRecords==#records and footer.writtenRecords==#records,
            "incomplete EarlyMovement worker completion stream")
        local witness,seen=nil,{}
        for i,row in ipairs(records) do
            assert(row.kind=="worker_completion" and row.schemaVersion==1 and row.pid==w.pid and row.incarnation==inc and
                row.sequence==i and src.positive(row.requestTick) and decimal_id(row.requestId) and not seen[row.requestId],
                "wrong or duplicate EarlyMovement native worker completion")
            seen[row.requestId]=true
            if row.outcome=="reply" then
                local digest=row.loadedModuleSha256
                assert(row.instanceId==loaded.instanceId and type(digest)=="string" and #digest==64 and
                    digest:match("^[0-9a-f]+$") and digest:upper()==module,
                    "native EarlyMovement worker loaded a different instance or module")
                local call=exchanges[inc][row.requestId]
                local accepted=validated[inc][row.requestId]
                if accepted then
                    assert(call and accepted.tick==call.tick and call.sequence<accepted.sequence and
                        accepted.sequence<stop.sequence,"missing ordered original EarlyMovement worker validation")
                    assert(call.tick==row.requestTick and call.requestTick==row.requestTick and
                        call.returnedRequestId==call.requestId and call.returnedIncarnation==inc and
                        loaded.sequence<call.sequence and call.sequence<stop.sequence and
                        (accepted.direction==-1 or accepted.direction==0 or accepted.direction==1) and
                        row.direction==accepted.direction and type(accepted.contactAck)=="boolean" and
                        row.contactAck==(accepted.contactAck and 1 or 0),
                        "EarlyMovement worker reply differs from the original Host exchange")
                    witness=witness or {CompletionSequence=i,ExchangeSequence=call.sequence,
                        ValidationSequence=accepted.sequence,RequestId=row.requestId}
                end
            else
                assert(faults[row.outcome] and row.instanceId==nil and row.loadedModuleSha256==nil,
                    "failed worker completion cannot attest loaded bytes")
            end
        end
        assert(witness,"missing a matching original EarlyMovement Host and worker reply")
        witness.ReadySequence,witness.ShutdownSequence=loaded.sequence,stop.sequence
        witness.Process,witness.Pid,witness.Incarnation=w.identity,w.pid,inc
        witness.InstanceId,witness.LoadedModuleSha256=loaded.instanceId,loaded.loadedModuleSha256
        witness.CompletionSha256,witness.LifetimeSha256=s.logSha256[leaf],w.lifetime.sha256
        table.insert(observed,witness)
    end
    return observed
end
