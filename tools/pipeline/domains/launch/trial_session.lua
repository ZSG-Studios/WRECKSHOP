-- The pre-start budget affects only ownership observation. Collection remains held.
function wait_for_ownership(context, trial, adapter)
    local tick = adapter.host_tick(context)
    local seconds = 30
    if tick ~= nil and tick < trial.AnchorTick then
        seconds = seconds + math.ceil((trial.AnchorTick - tick) / 60)
    end
    return adapter.wait_signal(context, adapter.BeforeB, adapter.Signals[adapter.BeforeB], seconds)
end

function require_companions(providers)
    for _, name in ipairs({"Get-LiveManagedTrialNativeObservation", "Get-LiveManagedTrialHostReceipt",
                           "Resolve-LiveTrialPublicFinish"}) do
        assert(type(providers[name]) == "function", "Selected trial awaits its reviewed public observer: " .. name)
    end
end

local workers = import("trial_worker", {rootdir=os.scriptdir(),anonymous=true})
local ids = import("identity", {rootdir=path.join(os.scriptdir(),"../gameplay/session"),anonymous=true})
local modes = {GameplayZero="zero", GameplayImpaired="impaired"}
local origins = {Authority="host.trace.jsonl.authority.jsonl",Worker="worker.log",
                 WorkerLifetime="worker.log.lifetime-1.jsonl",A="client-a.log",B="client-b.log"}
local plan_leaf = "materialized-plan.json"
local bytes = import("core.base.bytes")

local function natural(value)
    return type(value) == "number" and value > 0 and value % 1 == 0 and value <= 9007199254740991
end

local function verify_file(file, expected)
    assert(type(expected) == "string" and #expected == 64 and expected:match("^[0-9A-F]+$") and
           os.isfile(file) and not os.islink(file) and hash.sha256(file):upper() == expected,
           "Missing or changed selected trial original " .. path.filename(file))
end

-- The provider must decode its original observations and records through this
-- same instance. A wide identity from another leg is never interchangeable.
function codec(core)
    return ids.codec(path.join(os.scriptdir(),"../gameplay"),core)
end

-- Projects one closed leg only. Comparison and independent review occur separately.
function collect(data, source, root, acquired_host)
    if not source then
        raise("Supplemental gameplay collection is held pending an approved producer and observation route")
    end
    local mode, run, anchor = source.mode, source.run, source.anchorTick
    local leg = modes[mode]
    assert(leg and source.released == true and source.normalIdentitySetup == true and source.deadlinesMet == true and
           (natural(run) or ids.wide(run)) and source.identity == run and
           natural(anchor) and anchor > 2700 and anchor <= 9007199254740991 - 869,
           "Missing original selected role setup, deadlines or teardown")
    assert(type(source.runId) == "string" and source.runId:match("^[%w][%w._%-]*$") and
           path.filename(source.dir) == source.runId and path.filename(source.collectionDir) == source.runId,
           "Selected originals do not belong to the same leg")
    local routing = import("trial_routing", {rootdir=os.scriptdir(),anonymous=true})
    assert(routing.route(mode,source.runId,".exe"), "Selected run label differs from its mode")
    local plan_path = path.join(source.collectionDir,plan_leaf)
    local function originals()
        verify_file(plan_path,source.planSha256)
        for _,leaf in pairs(origins) do verify_file(path.join(source.dir,leaf),source.originals[leaf]) end
        for _,leaf in ipairs({"client-a.trace.jsonl","client-b.trace.jsonl"}) do
            verify_file(path.join(source.dir,leaf),source.originals[leaf])
        end
    end
    originals()
    local plan = data.read(plan_path)
    local first, final = anchor + 812, anchor + 869
    assert(plan.Mode == mode and plan.AnchorTick == anchor and plan.SegmentTick == first and plan.FinalTick == final,
           "Missing original selected plan or T+57 boundary")

    local authority = import("trial_authority", {rootdir=os.scriptdir(),anonymous=true})
    local baselines = import("trial_baselines", {rootdir=os.scriptdir(),anonymous=true})
    local observed = authority.closed(data,source,first,final)
    local host, worker = source.records[1].identity, source.worker
    assert(observed.AuthoritySha256 == source.originals[origins.Authority] and
           data.is_object(worker) and worker.role == "Worker" and worker.log == "worker.log" and
           (natural(worker.identity) or ids.wide(worker.identity)) and worker.identity ~= host and worker.identity ~= run and
           natural(worker.pid) and worker.exit == 0 and type(worker.exitedAt) == "string" and worker.exitedAt ~= "" and
           worker.sha256 == source.originals["worker.log"] and worker.run == run and worker.host == host and
           worker.parentPid == source.records[1].pid and worker.parentStartedAt == source.records[1].startedAt and
           type(worker.startedAt) == "string" and type(worker.parentStartedAt) == "string" and
           worker.parentStartedAt <= worker.startedAt and worker.startedAt < worker.exitedAt and
           worker.exitedAt <= source.records[1].exitedAt and
           worker.incarnation == 1 and type(worker.birthId) == "string" and worker.birthId:match("^[1-9]%d*$") and
           type(worker.startedRef) == "string" and worker.startedRef ~= "" and
           type(worker.exitedRef) == "string" and worker.exitedRef ~= "" and worker.startedRef ~= worker.exitedRef and
           type(worker.sourceId) == "string" and worker.sourceId ~= "" and
           natural(worker.startSequence) and natural(worker.exitSequence) and worker.startSequence < worker.exitSequence,
           "Missing matching original Worker terminal")
    local original_worker,recheck_worker = workers.bind(data,root,acquired_host,source,verify_file)
    local ids_seen, pids_seen = {[worker.identity]=true}, {[worker.pid]=true}
    assert(data.is_array(source.records),"Missing original selected role ledger")
    for _,role in ipairs(source.records) do
        assert(role.attempt == 1 and (natural(role.identity) or ids.wide(role.identity)) and
               natural(role.pid) and not ids_seen[role.identity] and not pids_seen[role.pid] and
               type(role.startedAt) == "string" and role.startedAt ~= "" and role.startedAt < role.exitedAt,
               "Missing or overlapping original selected role lifetime")
        ids_seen[role.identity], pids_seen[role.pid] = true,true
    end

    local fact = source.retainedFact
    assert(data.is_object(fact) and fact.Run == run and fact.Session == run and fact.HostProcess == host and
           fact.WorkerProcess == worker.identity and fact.Tick == anchor - 2700 and natural(fact.SourceSequence) and
           natural(fact.SourceByteOffset) and natural(fact.SourceByteLength) and fact.SourceByteLength <= 8192,
           "Missing same-Host selected anchor observation")
    local raw = io.readfile(path.join(source.dir,observed.AuthorityLog),{encoding="binary"})
    local offset, length = fact.SourceByteOffset, fact.SourceByteLength
    assert(hash.sha256(bytes(raw)):upper() == observed.AuthoritySha256 and offset <= #raw - length and
           raw:byte(offset) == 10 and raw:find("\n",offset+1,true) == offset + length,
           "Changed or unbound original selected anchor bytes")
    local span = raw:sub(offset+1,offset+length)
    local row_sha = hash.sha256(bytes(span)):upper()
    local row = data.decode(span,observed.AuthorityLog)
    assert(row_sha == source.retainedRowSha256 and row.kind == "laneCommit" and row.snapshotStatus == "observed" and
           row.sequence == fact.SourceSequence and row.tick == fact.Tick,
           "Original selected anchor differs from the retained observation")
    local baseline = baselines.resolve(data,source,source.originals)
    local function recheck()
        originals()
        recheck_worker()
    end
    recheck()
    return {
        schemaVersion=1, mode=mode, runId=source.runId, sessionId=run, anchorTick=anchor,
        anchorSourceTick=fact.Tick, anchorLeadTicks=2700, materializedPlanSha256=source.planSha256,
        processes=source.records, workers=data.array({original_worker}),
        trialHandoff={status="host-bound",mode=mode,run=source.runId,NormalIdentitySetup=true,
            DeadlinesMet=true,TerminalComplete=true,authorityLog=observed.AuthorityLog,
            authoritySha256=observed.AuthoritySha256,retainedFact=fact,retainedRowSha256=row_sha,
            observedFinish=observed.Finish,Baselines=baseline}
    },recheck
end


function bind_stage(ctx,input,env,public,pins)
    local run = input.trialRoot
    local route = public.trial_route(ctx,env,path.filename(run),input.mode)
    local images, roles = public.images(env,route), {}
    for role,image in pairs(images) do roles[role] = path.relative(image,ctx.root):gsub("\\","/") end
    local stage = pins.verify_stage(ctx.root,path.join(run,"stage/stage.json"),roles,public.stage_target(env),route)
    assert(stage.RunPath == run and stage.ManifestSha256 == input.pins.StageManifestSha256 and
           stage.ProjectIdentity.Schema == 3 and stage.ProjectIdentity.ProtocolSha256 == input.pins.ProtocolSha256,
           "Selected project stage differs from its reviewed pins")
    for _,role in ipairs({"client","server","worker","module"}) do
        assert(stage.ArtifactSha256[role] == input.pins.ArtifactSha256[role],"Selected stage artifact changed")
    end
    verify_file(path.join(ctx.root,route.mismatchClient),input.pins.TrialMismatchSha256)
    input.trialImages = images
    input.trialCwd = path.join(run,"stage/movement")
end

local function digest(value)
    return type(value) == "string" and #value == 64 and value:match("^[0-9A-F]+$")
end

function host_acceptance(input, proof, pid, capture, sha)
    assert(type(proof) == "table" and proof.status == "host-bound" and proof.mode == input.mode and
           proof.runId == path.filename(input.trialRoot) and proof.pid == pid and proof.capture == capture and
           proof.stageSha256 == input.pins.StageManifestSha256 and digest(sha) and proof.acceptanceSha256 == sha and
           digest(proof.selectionSha256) and digest(proof.planSha256) and
           (natural(proof.run) or ids.wide(proof.run)) and proof.run == proof.session and
           (natural(proof.host) or ids.wide(proof.host)) and (natural(proof.worker) or ids.wide(proof.worker)) and
           natural(proof.anchorTick) and proof.anchorTick > 2700 and proof.anchorTick <= 9007199254740991 - 869,
           "Selected Host did not return the original matching Bound result")
    return {runId=proof.runId,run=proof.run,host=proof.host,worker=proof.worker,pid=pid,capture=capture,
            anchorTick=proof.anchorTick,planSha256=proof.planSha256,acceptanceSha256=sha,
            selectionSha256=proof.selectionSha256}
end

function prepare_request(input,role,request,selection)
    local host = role == "Host"
    assert(host or role == "A" or role == "B","Unexpected selected role")
    local argv, cwd = request.argv, request.cwd
    local image = input.trialImages[host and "server" or "client"]
    assert(type(argv) == "table" and argv[1] == image and cwd == input.trialCwd and
           argv[2] == (host and "--host" or "--join") and argv[3] == "movement" and
           #argv == (role == "A" and 7 or 5) and (role ~= "A" or argv[6] == "--script"),
           "Unexpected original selected role arguments")
    local bound = {image,"--gameplay-fixture",input.mode,role,"--"}
    for i=2,#argv do table.insert(bound,argv[i]) end
    local function verify()
        assert(request.cwd == cwd and #request.argv == #bound,"Selected role request changed")
        for index,arg in ipairs(bound) do assert(request.argv[index] == arg,"Selected role argument changed") end
        if not host then
            assert(selection and request.selectionSha256 == selection.selectionSha256 and
                   request.acceptanceSha256 == selection.acceptanceSha256,
                   "Selected client did not bind the accepted Host startup")
        end
    end
    request.argv = {}
    for i,arg in ipairs(bound) do request.argv[i] = arg end
    verify()
    return verify
end

function publish(ctx,input,data,source,host)
    assert(host and source.collectionDir == input.trialRoot and source.mode == input.mode and
           source.run == host.run and source.runId == host.runId and source.anchorTick == host.anchorTick and
           source.planSha256 == host.planSha256 and source.retainedFact.HostProcess == host.host and
           source.worker.identity == host.worker and source.records[1].pid == host.pid and
           source.records[1].capture == host.capture,
           "Selected closed source differs from the bound Host")
    local logs = path.relative(source.dir,path.join(ctx.root,".data/logs")):gsub("\\","/")
    assert(source.dir == input.trialRoot or (path.is_absolute(source.dir) and not logs:match("^%.%.") and
           not logs:find(":",1,true) and not os.islink(source.dir)),"Selected logs are outside the original run")
    local record = ctx.launch_record
    assert(record.released == true and source.released == true and record.command == "live-session" and
           record.host == "windows" and record.target == "windows" and
           record.source.before.sha256 == input.pins.SourceSha256 and record.source.after.sha256 == input.pins.SourceSha256,
           "Selected processes lack released, unchanged Windows inputs")
    local supervised = {}
    for _,attempt in ipairs(record.processes) do
        local role = attempt.role
        if role then
            assert(not supervised[role],"Duplicate original selected supervisor")
            supervised[role] = attempt
        end
    end
    local acquired_host = supervised.Host
    local function verify_terminals()
        assert(acquired_host and acquired_host.barriers and digest(host.acceptanceSha256) and
               acquired_host.barriers["supplemental-host-bound"] == host.acceptanceSha256 and
               digest(host.selectionSha256),"Selected setup differs from the acquired Host barrier")
        for _,original in ipairs(source.records) do
            local match = supervised[original.role]
            assert(match and match.directory == original.role and match.substep == "complete" and
                   match.cleanup_failed == false,"Selected role not cleanly supervised")
            local dir = path.join(ctx.work_dir,original.role)
            assert(os.isdir(dir) and not os.islink(dir),"Missing original selected role directory")
            verify_file(path.join(dir,"running.json"),match.runningSha256)
            verify_file(path.join(dir,"exit.json"),match.exitSha256)
            verify_file(path.join(dir,"terminal.json"),original.terminalSha256)
        end
    end
    local seen = {}
    for _,original in ipairs(source.records) do
        local match = supervised[original.role]
        assert(match and not seen[original.role] and match.closed == true and match.attempt == original.attempt and
               match.pid == original.pid and match.capture == original.capture and match.code == original.exit and
               match.startedAt == original.startedAt and match.exitedAt == original.exitedAt and
               match.terminal_sha256:upper() == original.terminalSha256,
               "Selected role terminal differs from the original supervisor")
        seen[original.role] = true
    end
    for role in pairs(supervised) do assert(seen[role],"Missing selected supervisor terminal") end
    verify_terminals()
    local launcher,recheck = collect(data,source,ctx.work_dir,acquired_host)
    launcher.materializedPlan = plan_leaf
    launcher.trialHandoff.hostAcceptanceSha256 = host.acceptanceSha256
    launcher.trialHandoff.selectionSha256 = host.selectionSha256
    launcher.evidenceLayer = "gameplay-trial-launcher-collection"
    local launcher_file,result_file = path.join(input.trialRoot,"launcher.json"),path.join(input.trialRoot,"result.json")
    for _,file in ipairs({launcher_file,result_file}) do
        assert(not os.exists(file) and not os.islink(file),"Preserving original selected receipt " .. path.filename(file))
    end
    assert(not ctx.cancelled(),"Selected collection cancelled")
    data.write(launcher_file,launcher)
    local launcher_sha = hash.sha256(launcher_file):upper()
    verify_terminals()
    recheck()
    assert(not ctx.cancelled(),"Selected collection cancelled before result")
    data.write(result_file,{run=host.runId,mode=source.mode,sessionId=host.run,result="pass",exitCode=0,
        evidenceLayer=launcher.evidenceLayer,launcher="launcher.json",launcherSha256=launcher_sha,
        hostAcceptanceSha256=host.acceptanceSha256,selectionSha256=host.selectionSha256,
        materializedPlan=plan_leaf,materializedPlanSha256=host.planSha256})
    -- Report the observed digests separately from the reviewer's per-leg
    -- Reviewed.HostAcceptanceSha256 and Reviewed.SelectionSha256 assertions.
    local result_sha = hash.sha256(result_file):upper()
    local refs = {Receipt={Path=result_file,Sha256=result_sha},Launcher={Path=launcher_file,Sha256=launcher_sha},
                  Plan={Path=path.join(input.trialRoot,plan_leaf),Sha256=host.planSha256}}
    for name,leaf in pairs(origins) do
        refs[name] = {Path=path.join(source.dir,leaf),Sha256=source.originals[leaf]}
    end
    return {run=host.runId,mode=source.mode,launcherSha256=launcher_sha,resultSha256=result_sha,
            hostAcceptanceSha256=host.acceptanceSha256,selectionSha256=host.selectionSha256,
            Sources={[modes[source.mode]]=refs}}
end
