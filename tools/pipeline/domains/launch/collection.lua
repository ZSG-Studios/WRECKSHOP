-- Join only closed, original observations. A collection receipt establishes
-- provenance for later readers, never independent review or a gameplay pass.
local json = import("core.base.json",{anonymous=true})
local stems = {Host="host",Blank="blank-client",A="client-a",B="client-b",
               BClean="client-b-2",BCrash="client-b-3",Incompatible="client-incompatible"}

local function original(file,pin)
    assert(os.isfile(file) and not os.islink(file),"Missing original collection file")
    local digest = hash.sha256(file):upper()
    assert(pin == nil or digest == pin,"Changed original collection file")
    return digest
end

-- The provider's numeric atoms belong to its own lossless JSON reader. Move
-- the exact tokens into the publication reader, without a double conversion.
local function transfer(v,data)
    if v == json.purenull or type(v) ~= "table" then
        if type(v) == "number" then
            assert(math.abs(v) <= 9007199254740991,"Imprecise original number")
            if v % 1 ~= 0 then return data.decode(string.format("%.17g",v),"collection number") end
        end
        return v
    end
    if v[false] ~= nil then
        local atom = data.decode(v[false],"collection token")
        assert(type(atom) == "table" and atom[false] == v[false],"Invalid original numeric token")
        return atom
    end
    local copy = data.is_array(v) and data.array() or {}
    for k,item in pairs(v) do copy[k]=transfer(item,data) end
    return copy
end

local function epoch(data,value)
    if type(value) ~= "string" then return value end
    assert(value:match("^[1-9]%d*$"),"Invalid observed epoch")
    return data.decode(value,"observed epoch")
end

local function bind_attempt(root,attempt,fact,record)
    local role = fact.role
    assert(stems[role] and attempt.directory == role and attempt.closed == true and
        attempt.cleanup_failed == false and attempt.substep == "complete" and
        attempt.pid == fact.pid and attempt.attempt == fact.attempt and attempt.code == fact.exit and
        attempt.capture == fact.nativeCapture and attempt.frameControlRequested == fact.frameControlRequested and
        type(fact.frameControlRequested) == "boolean" and attempt.stop == fact.stopDiagnostics and
        type(fact.stop) == "string" and type(attempt.startedAt) == "string" and
        type(attempt.exitedAt) == "string" and attempt.startedAt < attempt.exitedAt and
        record.role == role and record.pid == fact.pid and record.attempt == fact.attempt and
        record.native_capture == fact.nativeCapture and record.stop_mode == fact.stop and
        record.frameControlRequested == fact.frameControlRequested,
        "Original role, termination or lifetime observation differs")
    local dir = path.join(root,role)
    assert(os.isdir(dir) and not os.islink(dir) and fact.stdout == path.join(dir,"stdout.log") and
        fact.stderr == path.join(dir,"stderr.log") and fact.trace == path.join(root,role..".trace.jsonl") and
        attempt.terminal_sha256:upper() == fact.terminalSha256 and
        record.terminalSha256 == fact.terminalSha256 and record.stdoutSha256 == fact.stdoutSha256 and
        record.stderrSha256 == fact.stderrSha256 and record.sourceSha256 == fact.sourceSha256,
        "Original role paths or terminal pins differ")
    original(path.join(dir,"running.json"),assert(attempt.runningSha256))
    original(path.join(dir,"exit.json"),assert(attempt.exitSha256))
    original(path.join(dir,"terminal.json"),fact.terminalSha256)
end

-- Exported so the exit checks can publish a retained original without a session.
function publish_logs(root,joined,identity,paired)
    local directory = path.join(root,"logs")
    assert(not os.exists(directory) and not os.islink(directory),"Preserving prior public logs")
    os.mkdir(directory)
    joined.logDirectory,joined.logSha256 = "logs",{}
    local leaves = {}
    local function copy(file,leaf,pin,role)
        local dest = path.join(directory,leaf)
        assert(not leaves[file] and not os.exists(dest) and not os.islink(dest),"Duplicate public log")
        local sha = original(file,pin)
        os.cp(file,dest)
        original(dest,sha)
        original(file,sha)
        leaves[file],joined.logSha256[leaf] = {name=leaf,role=role},sha
        return leaf
    end
    for _,row in ipairs(joined.processes) do
        local role = row.role
        local stem = stems[role]
        row.log = copy(row.stdout,stem..".log",row.stdoutSha256,role)
        row.stderr = copy(row.stderr,stem..".stderr.log",row.stderrSha256,role)
        row.stdout = nil
        local trace = row.trace
        if role == "Host" then
            assert(row.authority == trace..".authority.jsonl","Changed original authority location")
            row.authority = copy(row.authority,stem..".trace.jsonl.authority.jsonl",row.sourceSha256,role)
        end
        if role ~= "Blank" and role ~= "Host" and row.sourceFile == trace then
            row.trace = copy(trace,stem..".trace.jsonl",row.sourceSha256,role)
        elseif os.isfile(trace) then
            row.trace = copy(trace,stem..".trace.jsonl",nil,role)
        else
            row.trace = nil
        end
        -- The client writes its clock trace beside its capture. It exists only
        -- after the capture finished, so a crashed client has none.
        local clock = trace..".clock.tsv"
        if role ~= "Host" and (os.exists(clock) or os.islink(clock)) then
            assert(row.trace,"Clock trace without its client trace")
            row.clock = copy(clock,row.trace..".clock.tsv",nil,role)
        end
        if joined.mode=="EarlyMovement" and (role=="A" or role=="B") then
            local session=identity.decimal(joined.sessionId)
            local expected=table.concat({"v1",session,session,role,"1",identity.decimal(row.identity),
                                         identity.decimal(row.pid)}," ")
            for _,suffix in ipairs({".ready",".release",".connecting"}) do
                local file=trace..suffix
                if paired then
                    assert(row.trace and os.isfile(file) and not os.islink(file) and os.filesize(file)==#expected,
                           "Missing paired client marker or trace")
                    local pin=original(file)
                    assert(io.readfile(file,{encoding="binary"})==expected,"Wrong paired client marker")
                    copy(file,row.trace..suffix,pin,role)
                else
                    assert(not os.exists(file) and not os.islink(file),"Unexpected paired client marker")
                end
            end
        end
        row.sourceFile = nil
    end
    -- Keep physical worker logs under their original names. A file alone
    -- cannot supply a process birth, owned exit or interruption verdict.
    for _,worker in ipairs(joined.workers) do
        local evidence = worker.lifetime
        copy(path.join(root,evidence.sourceLeaf),evidence.sourceLeaf,evidence.sha256,"Worker")
    end
    for _,file in ipairs(os.files(path.join(root,"worker.log*"))) do
        local name = path.filename(file)
        if name == "worker.log" or name:match("^worker%.log%.incarnation%-[1-9]%d*$") then
            local source = path.join(root,name)
            local existing = leaves[source]
            if existing then
                assert(existing.role == "Worker" and existing.name == name,"Conflicting original worker log")
            else
                copy(source,name,nil,"Worker")
            end
        end
    end
    return leaves
end

-- A steady run has no joined collection. Publish its pinned result, without
-- the collection's local paths.
function publish_steady(root,record,data)
    local file = path.join(root,"daybreak-collection.json")
    local digest = original(file,assert(record.daybreakEvidence.sha256))
    local retained = data.read(file)
    assert(retained.mode == "Steady" and retained.outcomes,"Missing original steady result")
    local directory = path.join(root,"logs")
    assert(not os.exists(directory) and not os.islink(directory),"Preserving prior public logs")
    os.mkdir(directory)
    local result = path.join(directory,"steady-result.json")
    data.write(result,{schemaVersion=1,scope=retained.scope,runId=retained.runId,sessionId=retained.sessionId,
        mode=retained.mode,planSha256=retained.planSha256,collectionSha256=digest,status=retained.status,
        outcomes=retained.outcomes})
    original(file,digest)
    record.logDirectory,record.logSha256 = "logs",{["steady-result.json"]=hash.sha256(result):upper()}
end

local function phases(data,source,leaves,roles)
    local names,rows = {},data.array()
    for name in pairs(source) do table.insert(names,name) end
    table.sort(names)
    for _,name in ipairs(names) do
        local sample = source[name]
        local file,line
        if type(sample.originalRef) == "string" then file,line=sample.originalRef:match("^(.*):([1-9]%d*)$") end
        local log = leaves[file]
        local child = log and roles[log.role]
        if child then
            assert((not sample.line or sample.line == tonumber(line)) and
                (not sample.process or sample.process == child.identity),"Original checkpoint source differs")
            table.insert(rows,{signal=name,role=child.role,attempt=child.attempt,process=child.identity,
                log=log.name,line=tonumber(line),epoch=epoch(data,sample.epoch),tick=sample.tick})
        end
    end
    return rows
end

function compose(ctx,input,closed,core)
    local opts = {rootdir=ctx.root,anonymous=true}
    local identity = import("tools.pipeline.domains.gameplay.session.identity",opts)
    local data = identity.codec(path.join(ctx.root,"tools/pipeline/domains/gameplay"),core)
    local root,record = ctx.work_dir,ctx.launch_record
    assert(record.command == "live-session" and record.host == "windows" and record.target == "windows" and
        record.released == true and record.source.before.sha256 == record.source.after.sha256 and
        record.source.after.sha256 == input.pins.SourceSha256 and record.daybreakEvidence.path == "daybreak-collection.json",
        "Missing original closed Windows source")
    local file,plan = path.join(root,"daybreak-collection.json"),path.join(root,"materialized-plan.json")
    local digest = original(file,assert(record.daybreakEvidence.sha256))
    local planDigest = original(plan,assert(closed.materializedPlanSha256))
    local retained = data.read(file)
    local materialized = data.read(plan)
    local session = transfer(closed.sessionId,data)
    assert(closed.schemaVersion == 1 and closed.subject == "experiences/movement/multiplayer" and
        closed.mode == input.mode and closed.scope == retained.scope and closed.mode == retained.mode and
        closed.runId == retained.runId and session == retained.sessionId and retained.planSha256 == planDigest and
        retained.schemaVersion == 1 and retained.status == "original-collection-only; independent-closed-review-required" and
        closed.evidenceLayer == "collection-only; independent-closed-review-required" and
        materialized.Subject == closed.subject and materialized.Mode == closed.mode and
        materialized.AnchorTick == closed.anchorTick,"Different original session or materialized plan")
    local joined = {schemaVersion=1,subject=closed.subject,runId=closed.runId,sessionId=session,mode=closed.mode,
        scope=closed.mode == "Full" and "windows-live" or closed.scope,collectionScope=closed.scope,
        evidenceLayer="launcher-collection",materializedPlan="materialized-plan.json",materializedPlanSha256=planDigest,
        anchorTick=closed.anchorTick,anchorSourceTick=closed.anchorSourceTick,anchorLeadTicks=closed.anchorLeadTicks,
        sourceSha256=input.pins.SourceSha256,stageManifestSha256=input.pins.StageManifestSha256,
        scenarioSha256=input.pins.ScenarioSha256,pinsSha256=input.pinsSha256,artifacts=input.pins.ArtifactSha256,
        d29StartupBinding=retained.d29StartupBinding,fullDisplayApplication=retained.fullDisplayApplication,
        fullDisplayApplicationPins=retained.fullDisplayApplicationPins,
        fullReviewPlan=retained.fullReviewPlan,controls=data.array(retained.controls),
        LifetimeReview=retained.LifetimeReview,SharedScopeReview=retained.SharedScopeReview,
        processes=data.array(),operations=data.array(),roleIdentities={}}
    local facts,roles = {},{}
    for _,fact in ipairs(closed.processes) do
        assert(stems[fact.role] and not facts[fact.role],"Duplicate or unknown closed role")
        facts[fact.role]=fact
    end
    for _,attempt in ipairs(record.processes) do
        local role = attempt.role
        if not role then
            -- Git snapshots and tool helpers are operations, never gameplay roles.
            table.insert(joined.operations,transfer(attempt,data))
        else
            local fact = assert(facts[role],"Missing original role")
            local observed = assert(retained.records[role],"Missing pinned role")
            bind_attempt(root,attempt,fact,observed)
            local row = transfer(attempt,data)
            row.identity = transfer(fact.identity,data)
            assert(row.identity == observed.identity and observed.run == session,"Different original process identity")
            row.exit,row.stopDiagnostics,row.stop = fact.exit,row.stop,fact.stop
            row.baselineEpoch = epoch(data,observed.baselineEpoch)
            row.stdout,row.stderr,row.trace,row.authority = fact.stdout,fact.stderr,fact.trace,fact.authority
            row.stdoutSha256,row.stderrSha256 = fact.stdoutSha256,fact.stderrSha256
            row.sourceFile,row.sourceSha256 = observed.source_file,fact.sourceSha256
            joined.roleIdentities[role],roles[role],facts[role] = row.identity,row,nil
            table.insert(joined.processes,row)
        end
    end
    assert(roles.Host and table.empty(facts),"Unmatched original process")
    for role in pairs(retained.records) do assert(roles[role],"Unmatched retained process") end
    local lifetimes = import("tools.pipeline.domains.launch.worker_lifetimes",opts)
    joined.workers = lifetimes.publish(root,roles.Host,retained,data)
    local paired=record.earlyStartup and record.earlyStartup.pairedReadiness
    if paired then
        assert(joined.mode=="EarlyMovement" and roles.A and roles.B,"Unexpected paired collection")
        joined.pairedReadinessVersion=1
    end
    local leaves = publish_logs(root,joined,identity,paired)
    joined.phases = phases(data,retained.phases,leaves,roles)
    if input.mode == "Full" then
        local observations = import("tools.pipeline.domains.launch.full_observations",opts)
        observations.publish(root,joined,roles,closed,retained,materialized,data)
        local controls = import("tools.pipeline.domains.launch.control_receipts",opts)
        joined.controls = controls.publish(root,record,joined,roles.Host,materialized,data)
        local interruption = import("tools.pipeline.domains.launch.worker_interruption",opts)
        joined.workerInterruption = interruption.publish(root,joined,roles.Host,retained,materialized,data)
        for _,source in ipairs({record,closed,retained}) do
            if source.workerInterruption ~= nil and source.workerInterruption ~= json.purenull then
                local previous = transfer(source.workerInterruption,data)
                for key,value in pairs(previous) do
                    assert(joined.workerInterruption[key] == value,"Conflicting original worker interruption at " .. key)
                end
            end
        end
    elseif input.mode == "ContactDenial" then
        local contact = import("tools.pipeline.domains.launch.contact",opts)
        contact.compose(input.contact,joined,roles,retained,data,record)
    elseif input.mode == "RejoinVariant" then
        local rejoin = import("tools.pipeline.domains.launch.rejoin",opts)
        rejoin.compose(ctx,input,joined,roles,retained,materialized,data)
    end
    original(file,digest)
    original(plan,planDigest)
    return joined,data.write
end
