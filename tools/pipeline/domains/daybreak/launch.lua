-- Repository-owned connection/admission provider. Hook inputs remain opaque pinned data, never executable code.
local pcall=import("lib.lua.pcall",{anonymous=true})
local json=import("core.base.json",{anonymous=true})
local attempts={Host=1,Blank=1,A=1,B=1,BClean=2,BCrash=3,Incompatible=1}
local function pin(v) return type(v)=="string" and #v==64 and v:match("^[0-9A-F]+$")~=nil end
local function ordinary(file)
    assert(path.is_absolute(file) and not file:find("%z") and not file:find("$(",1,true),"nonordinary provider path")
    for piece in file:gmatch("[^/\\]+") do assert(piece~=".." and piece~=".","nonordinary provider component") end
    local p=file;while p~=path.directory(p) do assert(not os.islink(p),"redirected provider path");p=path.directory(p) end
    return file
end
local function prepare_owned(ctx,input,flags,deadline,data,special)
    assert(ctx.host=="windows" and not ctx.offline and not ctx.slot and type(deadline)=="number","ordinary Windows primary session required")
    local opt={rootdir=ctx.root,anonymous=true}
    local core=import("tools.pipeline.core.data",opt)
    local native=import("tools.pipeline.domains.launch.process",opt)
    local build=import("tools.pipeline.core.build",opt)
    local e=native.environment(ctx)
    local pins=input.pins
    assert(type(input.frame_control_requested)=="boolean","original Launch frame-control selection is absent or untyped")
    assert(pin(pins.PrivateHelperSha256) and core.is_object(pins.RoleBuildSha256),"independently reviewed native helper/package pins required")
    input.verify()
    local full_module=import("tools.pipeline.domains.daybreak.full",opt)
    local full_public=import("tools.pipeline.domains.gameplay.plan.full",opt)
    -- Full and protocol require their original independently reviewed producer
    -- contracts, not the ordinary prefix as a substitute.
    if input.mode=="Full" then
        input.d29=full_module.selection(input,flags,core)
    elseif input.mode=="Protocol" then
        assert(pin(input.incompatible) and input.incompatible~=pins.ArtifactSha256.client,"independently reviewed distinct incompatible binary required")
    elseif input.mode=="RejoinVariant" then
        assert(input.variant==flags.variant and (input.variant=="crash-rejoin-inside-timeout" or input.variant=="crash-rejoin-moving-owner" or input.variant=="concurrent-same-player"),"original variant selection differs")
        local file=ordinary(path.absolute(flags["variant-registry-file"],ctx.root))
        assert(hash.sha256(file):upper()==flags["variant-registry-sha256"],"original variant registry changed")
        input.registry=core.read(file)
    end
    -- The selected hook is a dependency pin, never code loaded from a parameter.
    -- These diagnostic entries use this actual fixed imported provider below.
    if input.mode=="EarlyMovement" or input.mode=="Full" and input.d29.Case=="FullDisplay" or
        input.mode=="RejoinVariant" and (input.variant=="crash-rejoin-inside-timeout" or input.variant=="crash-rejoin-moving-owner") then
        local imported=ordinary(path.join(ctx.root,"tools/pipeline/domains/daybreak/connection.lua"))
        local selected=ordinary(path.absolute(flags["connection-hooks"],ctx.root))
        assert(selected==imported and pin(pins.HookSha256) and hash.sha256(imported):upper()==pins.HookSha256,
            "reviewed hook must bind the actual installed portable connection provider")
        if ctx.launch_record then
            ctx.launch_record.providerHook={path="tools/pipeline/domains/daybreak/connection.lua",sha256=pins.HookSha256,
                semantics="fixed imported provider dependency; parameter is never evaluated"}
        end
    end
    assert(special or input.mode=="Full" or input.mode=="EarlyMovement" or input.mode=="H11" or input.mode=="OfflineLocal" or input.mode=="LaneLimit" or input.mode=="RejoinVariant" or input.mode=="Protocol","held or unreviewed session selection")
    for _,field in ipairs({"WRECKSHOP_ORDINARY_FULL_SELECTION","WRECKSHOP_CONTACT_DENIAL_SELECTION","WRECKSHOP_H11_SELECTION"}) do
        assert(not os.getenv(field),"inherited fixture selection conflicts with original setup")
    end
    if input.mode=="H11" then
        local selected=pins.H11StartupSelection
        assert(core.is_object(selected) and selected.SchemaVersion==1 and selected.Kind=="SupervisedH11" and
            selected.ScriptParticipant=="A:1" and selected.OpenSeconds==30 and selected.AlignedTick==1800 and
            type(selected.SetupReviewRef)=="string" and selected.SetupReviewRef:match("%S") and #selected.SetupReviewRef<=256,
            "independently reviewed original H11 designation required")
        for _,name in ipairs({"ScenarioSha256","SourceSha256","HookSha256"}) do
            assert(pin(selected[name]) and selected[name]==pins[name],"original H11 reviewed input correspondence differs")
        end
        assert(os.getenv("WRECKSHOP_LIVE_UPDATE_TIMING")=="1" and not os.getenv("WRECKSHOP_FRAME_CONTROL"),"original H11 timing selection differs")
    end
    local images,requests,records,finished={}, {},{},{}
    local original_attempts={}
    for _,row in ipairs(pins.RoleArtifacts) do
        assert(row.Role=="server" or row.Role=="client" or row.Role=="worker","unrelated role artifact")
        assert(not images[row.Role] and row.Sha256==pins.ArtifactSha256[row.Role] and type(row.Path)=="string" and
            not path.is_absolute(row.Path),"ambiguous original role image")
        images[row.Role]=ordinary(input.trialImages and assert(input.trialImages[row.Role]) or path.absolute(row.Path,ctx.root))
        assert(os.isfile(images[row.Role]) and hash.sha256(images[row.Role]):upper()==row.Sha256,"changed original role image")
    end
    assert(images.server and images.client and images.worker and path.directory(images.server)==path.directory(images.worker),"original role image set incomplete")
    for _,name in ipairs({"server","client"}) do
        assert(pin(pins.RoleBuildSha256[name]),"original package receipt pin missing")
        local bound=build.private_role(ctx,e,images[name],pins.PrivateHelperSha256)
        assert(bound.receiptSha256==pins.RoleBuildSha256[name],"original package receipt differs")
    end
    local run_root=path.directory(path.absolute(flags["pins-file"],ctx.root))
    local stage=ordinary(input.trialRoot and path.join(input.trialRoot,"stage") or path.join(run_root,"stage"))
    local manifest=path.join(stage,"stage.json")
    assert(os.isdir(stage) and os.isfile(manifest) and hash.sha256(manifest):upper()==pins.StageManifestSha256,"original staged setup changed")
    local public=import("tools.pipeline.domains.launch.public",opt)
    local source_pins=import("tools.pipeline.domains.launch.pins",opt)
    local packages=import("tools.pipeline.domains.launch.stage",opt)
    local role_paths={}
    for name,file in pairs(input.trialImages or public.images(e)) do
        assert(images[name]==file,"role path differs from original platform-owned publication")
        role_paths[name]=path.relative(file,ctx.root):gsub("\\","/")
    end
    local function verify_stage()
        local checked=source_pins.verify_stage(ctx.root,manifest,role_paths,public.stage_target(e),input.trialRoute)
        assert(checked.ManifestSha256==pins.StageManifestSha256,"original stage receipt changed")
        source_pins.verify_identity(checked.ProjectIdentity,pins.ProtocolSha256)
        if input.mode=="Protocol" then
            local diagnostic=source_pins.project_identity(path.join(stage,"movement"),checked.Files,2)
            assert(diagnostic.Schema==2 and diagnostic.ProtocolSha256~=pins.ProtocolSha256,"original incompatible project schema is not distinct")
            assert(not input.diagnosticProjectSha256 or input.diagnosticProjectSha256==diagnostic.ProtocolSha256,"original incompatible schema changed")
            input.diagnosticProjectSha256=diagnostic.ProtocolSha256
        end
        for name,digest in pairs(pins.ArtifactSha256) do assert(checked.ArtifactSha256[name]==digest,"original staged artifact differs") end
        assert(checked.PrivateHelper.sha256==pins.PrivateHelperSha256 and checked.PrivateHelper.client==pins.RoleBuildSha256.client and
            checked.PrivateHelper.server==pins.RoleBuildSha256.server,"original staged helper receipts differ")
        packages.package_identity(ctx,e,images,checked.PrivateHelper)
    end
    local original_verify=input.verify
    input.verify=function() original_verify();verify_stage() end
    input.verify()
    local stock=core.read(input.scenario)
    local frozen=core.read(path.join(ctx.root,"tools/pipeline/domains/gameplay/plan/pins.json"))
    assert(hash.sha256(input.scenario):upper()==frozen.StockDigest:upper(),"original stock scenario differs")
    if input.mode=="Full" then
        local file=ordinary(path.join(ctx.root,"tools/pipeline/domains/gameplay/plan/display.json"))
        assert(hash.sha256(file):upper()==frozen.DisplayDigest:upper(),"original display separation changed")
        input.display=core.read(file)
        local claim,display=full_public.prepare(ctx,input,flags)
        assert(claim.Case==input.d29.Case,"independent public Full selection contradicts authenticated setup")
        input.d29=claim;input.display=display
        local oracle=ordinary(path.join(ctx.root,"tools/pipeline/domains/gameplay/compare/checkpoints.json"))
        assert(hash.sha256(oracle):upper()==frozen.OracleDigest:upper(),"original Full oracle changed")
        input.full_oracle=core.read(oracle)
    end
    local subject=stock.Subject;assert(subject=="experiences/movement/multiplayer","wrong gameplay subject")
    -- Prospective local capture allocations only. They confer no admission, lifetime or scope evidence.
    local label=input.trialRoot and path.filename(input.trialRoot) or "live-"..hash.uuid4():gsub("-",""):lower()
    if input.mode=="Full" and input.d29.Case=="FullDisplay" then
        label=path.filename(run_root)
        assert(label:match("^%d%d%d%d%-%d%d%-%d%d_%d%d%-%d%d%-%d%d[_%d]*%-s1%-full%d+$"),"original selected Full stage/run label required")
    end
    local run=tonumber(hash.uuid4():gsub("-",""):sub(1,7),16)+1
    local captures={Host=run+1,A=run+2,B=run+3,BClean=run+4,BCrash=run+5,Blank=run+6,Incompatible=run+7}
    local frame_root=ordinary(path.join(ctx.work_dir,"frames"));assert(not os.exists(frame_root));os.mkdir(frame_root)
    local obs=import("tools.pipeline.domains.daybreak.observations",opt).open(ctx,core,data)
    local visual=import("tools.pipeline.domains.daybreak.frames",opt)
    local outcomes=import("tools.pipeline.domains.daybreak.outcomes",opt)
    local rejoin=import("tools.pipeline.domains.daybreak.rejoin",opt)
    local protocol=import("tools.pipeline.domains.daybreak.protocol",opt)
    local session_order=import("tools.pipeline.domains.daybreak.session_order",opt)
    local worker_completion=import("tools.pipeline.domains.daybreak.worker_completion",opt)
    local worker_evidence=import("tools.pipeline.domains.daybreak.worker_evidence",opt)
    local barrier_evidence=import("tools.pipeline.domains.daybreak.barrier_evidence",opt)
    local connection=import("tools.pipeline.domains.daybreak.connection",opt).open(ctx,e,images.server,pins.PrivateHelperSha256,deadline,
        {image=pins.ArtifactSha256.server,receipt=pins.RoleBuildSha256.server,exercise=input.mode=="Full" and input.d29.Case or nil})
    local provider={images=images,scope=special and special.scope or ({Full="windows-live-full",H11="windows-live-h11",EarlyMovement="windows-live-early-movement",OfflineLocal="windows-live-offline-local",LaneLimit="windows-live-lane-limit",RejoinVariant="windows-live-rejoin-variants",Protocol="windows-live-protocol"})[input.mode]}
    if input.mode=="Protocol" then
        provider.incompatible=ordinary(path.join(e.role_root,"client","wreckshop-client-incompatible"..e.suffix))
        assert(os.isfile(provider.incompatible) and hash.sha256(provider.incompatible):upper()==input.incompatible,"original incompatible image pin differs")
        provider.incompatible_binding=build.private_role(ctx,e,provider.incompatible,pins.PrivateHelperSha256)
    end
    local function expected_attempt(role) return input.mode=="Protocol" and role=="B" and 2 or attempts[role] end
    provider.runtime_signals={}
    if input.mode=="Full" then
        local display
        if input.d29.Case=="FullDisplay" then
            display={Mode="Full",ScenarioSha256=pins.ScenarioSha256,Run=run,Session=run,HostProcess=captures.Host}
        end
        provider.d29StartupBinding=full_public.bind(input.d29,run,display)
    end
    local phases,worker_occurrences,worker_starts,worker_stops={}, {},{},{}
    local full_owner,full_io;local control_receipts={}
    local executed,verified,workers_drained=false,false,false
    local function budget()
        assert(not ctx.cancelled() and os.mclock()<deadline,"original session cancelled or deadline elapsed")
    end
    -- Cached original observations only. No read, scan, receipt request or
    -- native-clock inference is introduced on these diagnostic paths.
    local function observed_host()
        local host=records.Host
        local row=host and host.latest_tick and obs.commits[host.latest_tick]
        if not row or obs.journal[row.sequence]~=row or row.tick~=host.latest_tick or
            row.originalRef~=host.authority..":"..(row.sequence+1) then return json.purenull end
        local source=path.relative(host.authority,ctx.work_dir):gsub("\\","/")
        return {tick=row.tick,sequence=row.sequence,line=row.sequence+1,source=source,ref=source..":"..(row.sequence+1),
            retainedRawSha256=obs.digest(row.originalRaw),rawEncoding="cached originalRaw without line terminator",
            status="original-retained-lane-commit; sample-time-unavailable"}
    end
    local function observed_actor(role)
        local r=records[role];if not r then return json.purenull end
        local original=original_attempts[role] and original_attempts[role].source
        return {role=role,attempt=r.attempt,pid=r.pid,capture=r.native_capture,identity=r.identity,
            acquisition=original and {source=original.directory.."/running.json",sha256=original.runningSha256 or json.purenull,
                capture=original.capture,pid=original.pid or json.purenull} or json.purenull}
    end
    local function cutoff_observed(name,role,cutoff,comparison,sample,category)
        -- Diagnostic failure must never replace the original failure outcome.
        pcall(function()
            local record=ctx.launch_record;if type(record)~="table" then return end
            record.daybreakDiagnostics=record.daybreakDiagnostics or core.array({})
            local row={schemaVersion=1,category=category or "registered-cutoff",clock="xmake-os.mclock-ms",failureObservedMs=os.mclock(),
                mode=input.mode,runId=label,run=run,session=run,name=name,requestedRole=role,cutoff=cutoff,comparison=comparison,
                actor=observed_actor(role),host=observed_actor("Host"),hostObservation=observed_host()}
            if sample and type(sample.originalRef)=="string" then
                local prefix=ctx.work_dir..path.sep();local ref=json.purenull
                if sample.originalRef:sub(1,#prefix)==prefix then ref=sample.originalRef:sub(#prefix+1):gsub("\\","/") end
                row.trigger={tick=sample.tick,line=sample.line or sample.sequence and sample.sequence+1,
                    ref=ref,process=sample.process or json.purenull}
            end
            table.insert(record.daybreakDiagnostics,row)
        end)
    end
    local function scan()
        local host=records.Host
        if host then obs.authority(host);obs.stdout(host) end
    end
    obs.on_authority=function(row)
        if (row.kind=="worker" or row.kind=="workerReady") and row.workerPid~=json.purenull and row.workerPid~=nil then
            local pid=obs.decimal(row.workerPid)
            assert(pid~="0" and (#pid<10 or #pid==10 and pid<="4294967295"),"invalid original worker process")
            worker_occurrences[pid]=row.originalRef
        end
        if row.kind=="workerReady" then
            local key=obs.decimal(row.workerPid).."/"..obs.decimal(row.incarnation)
            assert(not worker_starts[key],"duplicate original worker readiness")
            worker_starts[key]=row
        elseif row.kind=="workerShutdown" then
            local key=obs.decimal(row.workerPid).."/"..obs.decimal(row.incarnation)
            assert(not worker_stops[key],"duplicate original worker shutdown")
            worker_stops[key]=row
        end
    end
    local endpoint=flags.bind or "127.0.0.1:24061"
    local prepared=pcall(function()
    connection.prepare(endpoint)
    if special then special.initialize({ctx=ctx,input=input,flags=flags,e=e,images=images,connection=connection,records=records,requests=requests,finished=finished,original_attempts=original_attempts,phases=phases,obs=obs,run=run,captures=captures,label=label,stock=stock,stage=stage,provider=provider,budget=budget,scan=scan,build=build,pins=pins,core=core,worker_starts=worker_starts,worker_stops=worker_stops}) end
    if input.mode=="Full" then
        if input.d29.Case=="FullDisplay" then
            full_io=import("tools.pipeline.domains.daybreak.full_io",opt).open(ctx,e,function()
                budget();local selected=build.private_role(ctx,e,images.server,pins.PrivateHelperSha256)
                assert(selected.receiptSha256==pins.RoleBuildSha256.server,"original Full helper receipt differs");return selected
            end,path.join(stage,"movement"),deadline)
        end
        full_owner=full_module.open(ctx,input,core,obs,records,phases,run,captures.Host,label,full_io)
    end
    end)
    if not prepared then
        local cleaned=true
        local held=full_io or ctx.daybreak_full_custody
        if held then local ok=pcall(held.abort);cleaned=cleaned and ok end
        local ok=pcall(connection.release);cleaned=cleaned and ok
        local readers_closed,closed_result=pcall(obs.close);cleaned=cleaned and readers_closed and closed_result==true
        ctx.daybreak_preparation_result={primary="failed",cleanup_complete=cleaned}
        assert(cleaned,"original preparation failed; original cleanup unresolved and evidence preserved")
        raise("original supervised preparation failed after owned cleanup")
    end
    local function recipe(role)
        assert(provider.plan,"original post-Host plan not frozen")
        local found
        for _,step in ipairs(provider.plan.Steps) do
            if (step.Action=="Start" or step.Action=="ProbeProtocol") and (({BOriginal="B",BReplacement="BClean"})[step.Role] or step.Role)==role then assert(not found,"duplicate original role recipe");found=step end
        end
        return assert(found,"role absent from original selected plan")
    end
    function provider.request(role,attempt)
        budget();assert(expected_attempt(role)==attempt and not requests[role] and captures[role],"unselected or reused role attempt")
        local env={};local image=role=="Host" and images.server or role=="Incompatible" and provider.incompatible or images.client
        local name=role=="Host" and "server" or "client"
        local bound=build.private_role(ctx,e,image,pins.PrivateHelperSha256)
        assert(bound.receiptSha256==(role=="Incompatible" and provider.incompatible_binding.receiptSha256 or pins.RoleBuildSha256[name]),"original role package changed")
        for k,v in pairs(bound.envs) do env[k]=v end
        for _,field in ipairs({"WRECKSHOP_LOCAL_QUALIFICATION","WRECKSHOP_PHASE_TIMING","WRECKSHOP_LIVE_UPDATE_TIMING"}) do
            local value=os.getenv(field);assert(not value or value=="1","invalid ordinary diagnostic opt-in")
            if value then env[field]=value end
        end
        assert(not e.envs.WRECKSHOP_FRAME_CONTROL,"frame diagnostic must be supplied only to original A")
        env.WRECKSHOP_LIVE_RUN_ID=tostring(run);env.WRECKSHOP_LIVE_SESSION_ID=tostring(run)
        env.WRECKSHOP_LIVE_PROCESS_ID=tostring(captures[role])
        local trace=path.join(ctx.work_dir,role..".trace.jsonl")
        env.WRECKSHOP_LIVE_TRACE=trace
        local quit=path.join(connection.directory,role..".quit")
        assert(not os.exists(quit) and not os.exists(trace),"original role output already exists")
        local argv,cwd,step,issue_reference
        if role=="Host" then
            argv={image,"--host",stock.Experience,endpoint,connection.directory};cwd=path.join(stage,"movement")
            env.WRECKSHOP_HOST_QUIT_FILE=quit;env.WRECKSHOP_WORKER_LOG=path.join(ctx.work_dir,"worker.log")
            env.WRECKSHOP_LIVE_WORKER_SHA256=pins.ArtifactSha256.worker
            if input.mode=="Full" and input.d29.Case=="FullDisplay" then
                env.WRECKSHOP_ORDINARY_FULL_SELECTION=json.encode({schema=1,kind="SupervisedOrdinaryFull",run_label=label,
                    run=run,session=run,host=captures.Host,scenario_sha256=pins.ScenarioSha256},{pure=true})
            end
        elseif role=="Blank" then
            assert(input.mode=="Full","blank role is not part of this original case")
            argv={image};cwd=path.join(stage,"blank")
            env.WRECKSHOP_CLIENT_QUIT_FILE=quit;env.WRECKSHOP_PRESENTATION_TRACE="1"
            env.WRECKSHOP_FRAME_DIR=path.join(frame_root,role);assert(not os.exists(env.WRECKSHOP_FRAME_DIR));os.mkdir(env.WRECKSHOP_FRAME_DIR)
            env.WRECKSHOP_CLIENT_CAPTURE=trace;env.WRECKSHOP_CAPTURE_RUN_ID=tostring(run)
            env.WRECKSHOP_CAPTURE_SESSION_ID=tostring(run);env.WRECKSHOP_CAPTURE_PROCESS_ID=tostring(captures[role])
        else
            step=recipe(role);scan()
            if input.mode=="RejoinVariant" then
                if role=="B" then assert(records.Host.latest_tick<provider.plan.AnchorTick,"original variant anchor expired before first issue") end
            elseif role=="A" then
                assert(records.Host.latest_tick<provider.plan.AnchorTick,"original A anchor expired before issue")
            else
                assert(phases[provider.plan.BeforeB] and records.A and phases[provider.plan.BeforeB].process==records.A.identity,
                    "original A checkpoint must precede B issuance")
                if input.mode=="Protocol" and role=="B" then
                    assert(finished.Incompatible and phases["protocol-a-after"] and phases["protocol-host-after"] and
                        records.Host.latest_tick<provider.plan.Signals["b-first-join"].ByTick,"original protocol continuity window closed before B:2 issue")
                end
            end
            local player=role=="A" and "A" or "B"
            pcall(function()
                if ctx.launch_record then ctx.launch_record.daybreakIssueObservation={schemaVersion=1,mode=input.mode,runId=label,run=run,session=run,
                    role=role,attempt=attempt,status="requested; not-acquired",host=observed_actor("Host"),sample=observed_host()} end
            end)
            local ticket,issued_ref=connection.issue(player,attempt)
            issue_reference=issued_ref
            argv={image,"--join",stock.Experience,endpoint,ticket};cwd=path.join(stage,"movement")
            if step.Script then
                assert(os.isfile(step.Script) and not os.islink(step.Script) and hash.sha256(step.Script):upper()==step.ScriptSha256,"original authored script changed")
                table.insert(argv,"--script");table.insert(argv,step.Script)
            end
            env.WRECKSHOP_CLIENT_QUIT_FILE=quit;env.WRECKSHOP_PRESENTATION_TRACE="1"
            env.WRECKSHOP_FRAME_DIR=path.join(frame_root,role);assert(not os.exists(env.WRECKSHOP_FRAME_DIR));os.mkdir(env.WRECKSHOP_FRAME_DIR)
            env.WRECKSHOP_CLIENT_CAPTURE=trace
            env.WRECKSHOP_CAPTURE_RUN_ID=tostring(run);env.WRECKSHOP_CAPTURE_SESSION_ID=tostring(run);env.WRECKSHOP_CAPTURE_PROCESS_ID=tostring(captures[role])
            -- Only the original A may inherit the explicit PF1 diagnostic control.
            if os.getenv("WRECKSHOP_FRAME_CONTROL") then
                assert(input.mode=="EarlyMovement" and os.getenv("WRECKSHOP_FRAME_CONTROL")=="1","invalid frame diagnostic selection")
                if role=="A" then env.WRECKSHOP_FRAME_CONTROL="1" end
            end
            -- The issuer reference remains original custody metadata, never a new child command or identity.
        end
        if input.mode=="H11" then
            env.WRECKSHOP_H11_SELECTION=json.encode({schema=1,kind="SupervisedH11",run_label=label,run=run,session=run,
                host=captures.Host,capture=captures[role],role=role,attempt=1,open_seconds=30,aligned_tick=1800},{pure=true})
        end
        assert(os.isdir(cwd) and not os.islink(cwd),"original staged working directory missing")
        local request={argv=argv,cwd=cwd,envs=env,quit=quit,trace=trace,issuedEvidenceId=issue_reference,ticket=role~="Host" and role~="Blank" and argv[5] or nil,
            launched=step and {Role=role,Attempt=attempt,Script=step.Script,ScriptSha256=step.ScriptSha256} or nil}
        if special then special.role_request(role,request) end
        connection.expect(role);requests[role]=request
        return request
    end
    function provider.confirm_start(role,attempt,request)
        budget();assert(requests[role]==request and expected_attempt(role)==attempt and not records[role],"original role request substituted")
        local name=role=="Host" and "server" or "client"
        local image=role=="Incompatible" and provider.incompatible or images[name]
        local expected=role=="Incompatible" and input.incompatible or pins.ArtifactSha256[name]
        assert(request.argv[1]==image and hash.sha256(image):upper()==expected,"original role image changed")
        local bound=build.private_role(ctx,e,image,pins.PrivateHelperSha256)
        assert(bound.receiptSha256==(role=="Incompatible" and provider.incompatible_binding.receiptSha256 or pins.RoleBuildSha256[name]),"original role receipt changed")
        if request.ticket then connection.verify(request.ticket) end
        if request.launched and request.launched.Script then
            assert(hash.sha256(request.launched.Script):upper()==request.launched.ScriptSha256,"original script changed before admission")
        end
        if special and special.confirm_start then assert(special.confirm_start(role,request)==true,"selected original admission changed") end
        return true
    end
    local function original_launch_attempt(role,attempt,pid,directory,capture,closed)
        local rows=ctx.launch_record and ctx.launch_record.processes
        assert(type(rows)=="table","original Launch attempts unavailable")
        local relative=path.relative(directory,ctx.work_dir):gsub("\\","/")
        local found
        for _,entry in ipairs(rows) do
            if entry.capture==capture or entry.directory==relative then
                assert(entry.capture==capture and entry.directory==relative and entry.role==role and entry.attempt==attempt,
                    "crossed original Launch attempt identity")
                assert(not found,"ambiguous original Launch attempt");found=entry
            end
        end
        assert(found and type(found.frameControlRequested)=="boolean","original Launch frame-control boolean missing")
        assert(found.pid==nil or found.pid==pid,"original Launch PID differs")
        local eligible=input.mode=="EarlyMovement" and role=="A" and attempt==1
        assert(found.frameControlRequested==(input.frame_control_requested and eligible),"original Launch frame-control intent differs")
        local retained=original_attempts[role]
        if retained then
            assert(found==retained.source and found.frameControlRequested==retained.frameControlRequested,
                "original Launch attempt object or selection replaced")
        else
            assert(not closed,"original Launch acquisition was not retained")
            original_attempts[role]={source=found,frameControlRequested=found.frameControlRequested}
        end
        if closed then
            assert(found.pid==pid and found.closed==true and type(found.terminal_sha256)=="string" and
                found.terminal_sha256:upper()==records[role].terminalSha256,"original Launch terminal identity differs")
        end
        return found
    end
    function provider.started(role,attempt,pid,directory)
        assert(requests[role] and not records[role] and directory==path.join(ctx.work_dir,role),"original acquisition substituted")
        local running=core.read(path.join(directory,"running.json"))
        assert(running.schema==1 and running.pid==pid and type(pid)=="number" and pid>0,"original native acquisition missing")
        local r={role=role,attempt=attempt,pid=pid,identity=captures[role],run=run,session=run,directory=directory,
            stdout=path.join(directory,"stdout.log"),stderr=path.join(directory,"stderr.log"),capture=requests[role].trace,
            authority=requests[role].trace..".authority.jsonl",workerLog=requests[role].envs.WRECKSHOP_WORKER_LOG,issuedEvidenceId=requests[role].issuedEvidenceId,frames=requests[role].envs.WRECKSHOP_FRAME_DIR,native_capture=running.capture}
        assert(connection.register(r));records[role]=r
        original_launch_attempt(role,attempt,pid,directory,r.native_capture,false);budget()
        return true
    end
    local function wait_signal(name,signal,ops)
        local r=assert(records[signal.SourceRole],"original signal role absent")
        local until_time=math.min(deadline,os.mclock()+30000+math.max(0,(provider.plan.AnchorTick-(records.Host.latest_tick or 0))*1000/60))
        while os.mclock()<until_time do
            budget();ops.check();scan()
            if signal.Kind=="HostReady" then if r.online then return r.online end
            else
                local rows
                if signal.SourceRole=="Host" then
                    local selected=obs.commits[signal.Tick]
                    if selected then rows={selected}
                    elseif r.latest_tick and r.latest_tick>signal.Tick then cutoff_observed(name,signal.SourceRole,signal.Tick,"observed > registered");raise("original Host passed registered cutoff: %s",name) end
                else rows=obs.client_rows(r) end
                if rows then
                    for _,sample in ipairs(rows) do
                        local limit=signal.Kind=="FirstBaseline" and signal.ByTick or signal.Tick
                        if sample.tick>limit then cutoff_observed(name,signal.SourceRole,limit,"observed > registered",sample);raise("original observation passed its registered cutoff: %s",name) end
                        local selected=signal.Kind=="FirstBaseline" and sample.baseline or sample.tick==signal.Tick
                        if selected then
                            if signal.Kind=="FirstBaseline" then assert(not r.baselineEpoch and sample.epoch,"ambiguous original first baseline");r.baselineEpoch=sample.epoch
                            elseif signal.SourceRole~="Host" then assert(sample.epoch==r.baselineEpoch,"original client epoch changed") end
                            phases[name]=sample;return sample
                        end
                    end
                end
            end
            os.sleep(25)
        end
        cutoff_observed(name,signal.SourceRole,signal.ByTick or signal.Tick or json.purenull,"wait ended without required original observation",nil,"observation-wait-exhausted")
        raise("original registered phase was not observed: %s",name)
    end
    local barrier_count,barrier_lines=0,{}
    function provider.confirm_barrier(name,role,attempt,pid,capture,limit)
        budget();local r=assert(records[role])
        if special then
            assert(r.attempt==attempt and r.pid==pid and r.native_capture==capture and limit==deadline,"original selected barrier context differs")
            local projected=special.barrier(name,r,assert(provider.ops))
            if projected then return projected end
            assert(name=="host-ready","selected original barrier unavailable")
        end
        local signal=provider.plan and (provider.plan.Signals[name] or provider.runtime_signals[name])
        if (name=="protocol-host-after" or name=="protocol-a-after") and not signal then
            scan();local refusal=assert(phases["protocol-refusal"])
            local after=math.max(records.Host.latest_tick,refusal.tick)+6
            assert(after<provider.plan.Signals["b-first-join"].ByTick,"protocol refusal left no original A continuity window")
            provider.runtime_signals["protocol-host-after"]={Kind="ConfirmedTick",SourceRole="Host",Tick=after}
            provider.runtime_signals["protocol-a-after"]={Kind="ConfirmedTick",SourceRole="A",Tick=after}
            signal=provider.runtime_signals[name]
        end
        if name=="blank-menu-camera" and not signal then signal={Kind="BlankMenuCamera",SourceRole="Blank"};provider.runtime_signals[name]=signal end
        if name=="host-ready" and not signal then
            signal={Kind="HostReady",SourceRole="Host"};provider.runtime_signals[name]=signal
        end
        assert(signal and signal.SourceRole==role and r.attempt==attempt and r.pid==pid and r.native_capture==capture and
            limit==deadline,"original barrier context differs")
        local sample=phases[name]
        local until_time=math.min(deadline,os.mclock()+30000)
        if signal.Kind=="BlankMenuCamera" then
            while not sample do
                budget();provider.ops.check();sample=visual.observe(r,obs.fields,core)
                assert(os.mclock()<until_time,"original blank menu camera source missing");if not sample then os.sleep(50) end
            end
            r.visual=sample;phases[name]=sample
        elseif signal.Kind=="ProtocolRefusal" then
            local candidate=assert(records.Incompatible)
            core.write(path.join(ctx.work_dir,"protocol-attempt.json"),{schemaVersion=1,runId=label,sessionId=run,
                hostProcess=records.Host.identity,clientProcess=candidate.identity,attempt=candidate.attempt,pid=candidate.pid})
            while not sample do
                budget();provider.ops.check();scan()
                assert(records.Host.latest_tick<signal.ByTick,"protocol refusal missed original B cutoff")
                sample=protocol.refusal(obs,candidate,assert(phases["a-exit"]),pins.ProtocolSha256,input.diagnosticProjectSha256,signal.ByTick)
                assert(os.mclock()<until_time,"actual native protocol refusal source missing")
                if not sample then os.sleep(50) end
            end
            phases[name]=sample
            obs.data.write(path.join(ctx.work_dir,"protocol-refusal.json"),{schemaVersion=1,runId=label,sessionId=run,
                hostProcess=records.Host.identity,clientProcess=candidate.identity,attempt=candidate.attempt,
                sequence=sample.sequence,tick=sample.tick,reason=sample.reason,evidenceId=sample.evidenceId})
        elseif signal.Kind=="ReplacementFrame" or signal.Kind=="NativeBeforeExpiry" then
            while not sample do
                budget();provider.ops.check();scan()
                if records.Host.latest_tick and records.Host.latest_tick>signal.ByTick then cutoff_observed(name,role,signal.ByTick,"inclusive ByTick exceeded") end
                assert(records.Host.latest_tick<=signal.ByTick,"original replacement evidence missed Host cutoff")
                if signal.Kind=="ReplacementFrame" then
                    sample=rejoin.frame(records.B,records.BClean,obs,visual,core,signal.ByTick)
                else
                    sample=rejoin.replacement(records.B,records.BClean,obs,assert(phases["replacement-attempt"]),signal.ByTick)
                end
                local within_original_wait=os.mclock()<until_time
                if not within_original_wait then cutoff_observed(name,role,signal.ByTick,"wait ended without required original observation",nil,"observation-wait-exhausted") end
                assert(within_original_wait,"original replacement source observation missing")
                if not sample then os.sleep(25) end
            end
            phases[name]=sample
        elseif not sample then
            if signal.Kind=="HostReady" then
                while not r.online do budget();provider.ops.check();scan();assert(os.mclock()<until_time,"original Host ready source missing");os.sleep(25) end
                sample=r.online;phases[name]=sample
            else sample=wait_signal(name,signal,provider.ops) end
        end
        if name=="replacement-first-baseline" then
            local native_phase=assert(phases[input.variant=="concurrent-same-player" and "overlap-retired-old-generation" or "replacement-retired-old-peer-before-timeout"])
            assert(sample.epoch==obs.decimal(native_phase.admitted.epoch) and sample.tick>=native_phase.admitted.tick,"replacement baseline precedes actual activation")
        end
        if input.mode=="Full" and (name=="b-clean-away" or name=="b-crash-away") then
            full_module.retirement(name,provider.plan,records,sample,obs)
        elseif input.mode=="Full" and name=="fresh-worker-control" then
            assert(control_receipts[#control_receipts] and control_receipts[#control_receipts].Control=="fresh-worker-control" and
                control_receipts[#control_receipts].Tick<sample.tick,"original fresh worker control receipt missing")
        end
        if name=="single-generation-effect" then
            assert(input.mode=="RejoinVariant" and input.variant=="concurrent-same-player" and role=="Host" and
                sample==obs.commits[signal.Tick],"original concurrent effect source differs")
            assert(rejoin.effect(provider.plan,assert(records.BClean),assert(phases["original-holds-after-entry"]),
                assert(phases["overlap-retired-old-generation"]),sample,obs)==1,
                "original same-call replacement displacement missing")
        end
        assert(sample.originalRef and sample.originalRaw,"original barrier source bytes not retained")
        barrier_count=barrier_count+1
        local file=path.join(ctx.work_dir,"daybreak-barrier-"..barrier_count..".json")
        obs.data.write(file,{schemaVersion=1,name=name,role=role,attempt=attempt,pid=pid,capture=capture,
            source=sample,run=run,session=run,identity=r.identity,review="independent-closed-review-required"})
        local retained={name=name,role=role,attempt=attempt,pid=pid,capture=capture,run=run,session=run,identity=r.identity,
            observation=sample,originalRef=sample.originalRef,sha256=hash.sha256(file):upper()}
        if signal.Kind=="ReplacementFrame" or signal.Kind=="NativeBeforeExpiry" or signal.Kind=="ProtocolRefusal" or name=="single-generation-effect" or signal.Kind=="BlankMenuCamera" or
            input.mode=="Full" and (name=="fresh-worker-control" or name=="b-clean-away" or name=="b-crash-away") then
            return {name=name,role=role,attempt=attempt,pid=pid,capture=capture,sha256=retained.sha256}
        end
        local source=role=="Host" and signal.Kind=="ConfirmedTick" and r.authority or r.stdout
        retained.source=source;retained.rows=role~="Host" and obs.client_rows(r) or nil
        local signals=provider.plan and provider.plan.Signals[name]==signal and provider.plan.Signals or provider.runtime_signals
        local source_key=sample.originalRef:match("^(.*):%d+$")
        local result=barrier_evidence.project({name=name,role=role,attempt=attempt,pid=pid,capture=capture,run=run,session=run,
            identity=r.identity,now=math.floor(os.mclock()),deadline=math.floor(deadline),afterLine=barrier_lines[source_key] or 0,
            signals=signals,source=source},r,signal,sample,retained)
        barrier_lines[source_key]=sample.line or sample.sequence+1
        return result
    end
    function provider.request_stop(role,mode)
        budget();assert(mode=="Clean" or mode=="Crash","unregistered original stop kind")
        local r=assert(records[role]);local q=requests[role]
        assert(not r.stop_requested and not os.exists(q.quit) and not os.exists(path.join(r.directory,"exit.json")),"original stop is no longer eligible")
        if mode=="Crash" then
            assert((input.mode=="RejoinVariant" and role=="B" and (input.variant=="crash-rejoin-inside-timeout" or input.variant=="crash-rejoin-moving-owner") or input.mode=="Full" and role=="BClean") and
                r.baselineEpoch and provider.current_step and provider.current_step.BeforeTick and
                records.Host.latest_tick<provider.current_step.BeforeTick,"original crash baseline/window not eligible")
            r.stop_requested=true;r.stop_mode="Crash";return true
        end
        if role=="Incompatible" then
            assert(phases["protocol-refusal"],"incompatible clean stop requires actual native refusal")
        elseif role~="Host" then
            assert(role=="Blank" or r.baselineEpoch,"original first baseline required before clean leave")
            local until_time=math.min(deadline,os.mclock()+5000)
            while os.mclock()<until_time do
                budget();r.visual=visual.observe(r,obs.fields,core)
                if r.visual then break end
                os.sleep(100)
            end
            assert(r.visual,"original joined framebuffer evidence missing before stop")
        end
        connection.write(q.quit,"");r.stop_requested=true;r.stop_mode="Clean"
        local until_time=math.min(deadline,os.mclock()+10000)
        while not os.isfile(path.join(r.directory,"exit.json")) do budget();assert(os.mclock()<until_time,"original clean stop deadline exceeded");os.sleep(10) end
        local exited=core.read(path.join(r.directory,"exit.json"))
        assert(exited.capture==r.native_capture and exited.pid==r.pid and exited.code==0,"original clean terminal differs")
        return true
    end
    function provider.diagnostics(role,pid)
        local r=assert(records[role]);assert(r.pid==pid and r.stop_requested,"original stop diagnostic binding differs")
        local output,errors={},{}
        local raw=io.readfile(r.stdout,{encoding="binary"})
        assert(r.stop_mode=="Crash" or raw=="" or raw:sub(-1)=="\n","original stdout did not drain")
        for line in raw:gmatch("([^\n]*)\n") do
            line=line:gsub("\r$","")
            if line:match("^host_stop ") or line:match("^client_leave ") then table.insert(output,line) end
        end
        local err=io.readfile(r.stderr,{encoding="binary"})
        for line in err:gmatch("[^\r\n]+") do
            if line:match("^host stop ") or line:match("^client_leave phase=failed") then table.insert(errors,line) end
        end
        -- Epoch stays a native decimal lexeme; only a lossless exact Lua integer
        -- can enter the legacy stop codec, otherwise the stop remains refused.
        local epoch=r.baselineEpoch and tonumber(r.baselineEpoch) or nil
        if epoch then assert(string.format("%d",epoch)==r.baselineEpoch,"stop codec needs lossless original epoch") end
        return output,errors,epoch
    end
    function provider.stopped(role,pid,mode,evidence)
        local r=assert(records[role]);assert(r.pid==pid and (r.stop_requested or mode=="ObservedExit") and not finished[role],"original stop occurrence differs")
        local rows=connection.closed_roles(role);local row=assert(rows[role])
                assert(row.timed_out==false and row.cancelled==false,"original stop timed out or was cancelled")
        if mode=="Clean" then assert(row.code==0,"original normal stop was not observed")
        elseif mode=="Crash" then
            assert(row.code==0x57534352 and row.simulated_crash and evidence.crash and
                evidence.crash.request==row.simulated_crash.request and row.simulated_crash.capture==r.native_capture and
                row.simulated_crash.pid==r.pid and row.simulated_crash.role==role and row.simulated_crash.attempt==r.attempt,
                "original-handle crash receipt absent")
        else assert(evidence.verdict=="observed-exit" and (input.mode=="RejoinVariant" and input.variant=="concurrent-same-player" and role=="B" or
            input.mode=="Protocol" and role=="Incompatible" and phases["protocol-refusal"]),"unselected original observed exit") end
        r.stop=evidence;r.stop_mode=mode;r.terminalSha256=hash.sha256(path.join(r.directory,"terminal.json")):upper()
        local original=original_launch_attempt(role,r.attempt,pid,r.directory,r.native_capture,true)
        if input.variant=="crash-rejoin-moving-owner" and role=="B" then
            local file=path.join(r.directory,"exit.json")
            assert(pin(original.exitSha256) and os.isfile(file) and not os.islink(file) and
                hash.sha256(file):upper()==original.exitSha256:upper(),"original moving-owner exit digest differs")
            local observed=obs.data.read(file)
            assert(observed.schema==1 and observed.pid==r.pid and observed.capture==r.native_capture and
                observed.code==row.code,"original moving-owner exit identity differs")
            r.movingExit={Path=file,Sha256=original.exitSha256:upper()}
        end
        r.frameControlRequested=original.frameControlRequested;finished[role]=true
        if role=="Host" then obs.authority(r,true)
        elseif role~="Incompatible" and role~="Blank" then obs.client_rows(r,mode=="Clean")
        elseif role=="Incompatible" and os.isfile(r.capture) then obs.capture(r,mode=="Clean") end
        if role=="Blank" then obs.read_lines(r.stdout,function() end,true) end
        r.stdoutSha256=hash.sha256(r.stdout):upper();r.stderrSha256=hash.sha256(r.stderr):upper()
        r.source_file=role=="Host" and r.authority or role~="Blank" and os.isfile(r.capture) and r.capture or r.stdout
        r.sourceSha256=hash.sha256(r.source_file):upper()
        return true
    end
    local function early_verified()
        local names={"a-baseline","a-entry","a-held-inside","a-exit","b-first-join"}
        local before,entry,held,moved,joined
        for _,name in ipairs(names) do
            local sample=assert(phases[name],"original early checkpoint missing");local expected=provider.plan.Expected[name]
            assert(sample.positionMm[1]==expected.Xmm and sample.contacts==expected.Hits,"original early checkpoint differs from authored case")
            local commit=assert(obs.commits[sample.tick],"original early Host commit missing");local s=commit.snapshot
            local owner=s.owner~=json.purenull and obs.decimal(s.owner) or nil
            assert(obs.decimal(s.bodyId)==sample.bodyId and owner==sample.owner and obs.decimal(s.revision)==sample.revision and
                s.contacts==sample.contacts and #s.positionMm==3,"original Host/client snapshot differs")
            for i=1,3 do assert(s.positionMm[i]==sample.positionMm[i],"original Host/client position differs") end
            sample.hostSequence=commit.sequence
        end
        before,entry,held,moved,joined=phases[names[1]],phases[names[2]],phases[names[3]],phases[names[4]],phases[names[5]]
        local admission=assert(obs.admissions[records.A.baselineEpoch],"original A native admission missing")
        assert(before.tick<entry.tick and entry.tick<held.tick and held.tick<moved.tick and joined.tick>=moved.tick and
            before.bodyId==entry.bodyId and entry.bodyId==held.bodyId and held.bodyId==moved.bodyId and moved.bodyId==joined.bodyId and
            not before.owner and moved.owner==obs.decimal(admission.player) and entry.owner==moved.owner and held.owner==moved.owner and joined.owner==moved.owner and
            before.positionMm[1]~=moved.positionMm[1] and (#moved.revision>#before.revision or (#moved.revision==#before.revision and moved.revision>before.revision)),"original EarlyMovement body/owner lineage differs")
        local displacement=false
        for _,link in ipairs(obs.links) do
            if link.beforeXMm and link.afterXMm and link.beforeXMm~=link.afterXMm and obs.decimal(link.epoch)==records.A.baselineEpoch then
                local commit=obs.commits[link.tick]
                if commit and link.commitRef~=json.purenull and link.collectedRef~=json.purenull and
                    link.commitRef~=nil and link.collectedRef~=nil then
                    local collected=obs.journal[link.collectedRef]
                    if collected and collected.kind=="host_input_collected" and
                        obs.decimal(collected.peer)==obs.decimal(link.peer) and obs.decimal(collected.epoch)==obs.decimal(link.epoch) and
                        obs.decimal(collected.inputSequence)==obs.decimal(link.inputSequence) and collected.targetTick==link.targetTick and
                        obs.decimal(collected.collectOrdinal)==obs.decimal(link.collectOrdinal) and collected.action==link.action and
                        obs.decimal(collected.player)==obs.decimal(link.player) and obs.decimal(link.commitRef)==obs.decimal(commit.sequence) and
                        collected.sequence<link.sequence then displacement=true end
                end
            end
        end
        assert(displacement,"original EarlyMovement request-linked displacement missing")
        return true
    end
    function provider.execute(ops)
        assert(not executed,"original plan executed twice");executed=true
        provider.ops=ops
        if special then return special.execute(ops) end
        ops.start("Host",1)
        if input.mode=="RejoinVariant" or input.mode=="Protocol" or input.mode=="Full" then ops.barrier("Host","host-ready") end
        if input.mode=="Full" then
            assert(#stock.BlankSteps==3 and stock.BlankSteps[1].Action=="Start" and stock.BlankSteps[2].Signal=="blank-menu-camera" and stock.BlankSteps[3].Mode=="Clean","original blank prerequisite differs")
            ops.start("Blank",1);ops.barrier("Blank","blank-menu-camera");ops.stop("Blank","Clean")
        end
        local source_deadline=math.min(deadline,os.mclock()+30000)
        while not (records.Host.latest_tick and not table.empty(worker_occurrences)) do
            budget();ops.check();scan()
            assert(os.mclock()<source_deadline,"original Host tick/worker observation missing");os.sleep(25)
        end
        local source=records.Host.latest_tick
        local anchor=input.mode=="H11" and math.max(2726,source+stock.MinimumAnchorLeadTicks) or
            source+math.max(input.mode=="RejoinVariant" and 1500 or 2700,stock.MinimumAnchorLeadTicks)
        provider.plan=import("tools.pipeline.domains.daybreak.plan",opt).make(ctx,input,stock,anchor,source)
        if full_owner then
            full_owner.bind(provider.plan)
            provider.fullReviewPlan=full_public.handoff(ctx,input,flags,provider.d29StartupBinding,path.join(ctx.work_dir,"materialized-plan.json"))
        end
        if input.mode=="RejoinVariant" or input.mode=="Protocol" then
            local projected=session_order.project(input,provider.plan)
            assert(projected[1].kind=="start" and projected[1].role=="Host" and projected[2].value=="host-ready","original variant Host prefix differs")
            local remaining={};for i=3,#projected do table.insert(remaining,projected[i]) end
            return session_order.execute(remaining,ops,function(row)
                budget();scan();provider.current_step=row.source
                if row.source.BeforeTick then if records.Host.latest_tick and records.Host.latest_tick>=row.source.BeforeTick then cutoff_observed(row.value or row.kind,row.role,row.source.BeforeTick,"exclusive BeforeTick reached") end;assert(records.Host.latest_tick<row.source.BeforeTick,"original stop cutoff elapsed") end
                if input.mode=="RejoinVariant" and row.kind=="start" and row.role=="BClean" then
                    if input.variant=="crash-rejoin-inside-timeout" or input.variant=="crash-rejoin-moving-owner" then
                        assert(finished.B and records.B.stop and records.B.stop.verdict=="crash-exit" and row.source.After=="observed-crash-exit",
                            "replacement lacks actual original crash receipt")
                    else assert(row.source.After=="observed-original-still-live" and records.B and not finished.B,"original overlap selection differs") end
                end
                return true
            end,function(row)
                wait_signal(row.value,assert(provider.plan.Signals[row.value]),ops);return true
            end)
        end
        for step_number,step in ipairs(provider.plan.Steps) do
            budget();scan();provider.current_step=step
            if step.BeforeTick then if records.Host.latest_tick and records.Host.latest_tick>=step.BeforeTick then cutoff_observed(step.Control or step.Signal or step.Action,step.Role,step.BeforeTick,"exclusive BeforeTick reached") end;assert(records.Host.latest_tick<step.BeforeTick,"original Full operation cutoff elapsed") end
            if step.Action=="Start" then if step.Role~="Host" then ops.start(step.Role,step.Attempt or 1) end
            elseif step.Action=="Wait" then
                local signal=assert(provider.plan.Signals[step.Signal])
                if step.Signal=="host-ready" and phases["host-ready"] then signal=provider.plan.Signals[step.Signal] end
                if input.mode=="Full" and (step.Signal=="a-exit" or step.Signal=="b-first-join" or step.Signal=="fresh-worker-control" or
                    step.Signal=="b-clean-away" or step.Signal=="b-clean-rejoin" or step.Signal=="b-holds-before-crash" or step.Signal=="b-crash-away" or step.Signal=="b-crash-rejoin") then
                    ops.barrier(step.Role,step.Signal)
                else wait_signal(step.Signal,signal,ops) end
                if input.mode=="Full" and step.Signal=="b-first-join" and input.d29.Case=="FullDisplay" then
                    -- Client stdout may precede the complete original Host line.
                    local until_time=math.min(deadline,os.mclock()+30000)
                    while true do
                        budget();ops.check();scan()
                        assert(records.Host.latest_tick and records.Host.latest_tick<provider.plan.AnchorTick+1214,
                            "original Full publication missed B cutoff")
                        assert(os.mclock()<until_time,"original Full admission/base publication unavailable")
                        if obs.admissions[records.A.baselineEpoch] and obs.admissions[records.B.baselineEpoch] and
                            obs.commits[provider.plan.AnchorSourceTick] then break end
                        os.sleep(25)
                    end
                    assert(full_owner.submit())
                end
                if input.mode=="OfflineLocal" and step.Signal=="offline-settled" then
                    local until_time=math.min(deadline,os.mclock()+30000)
                    while not (outcomes.inputs(records.A,phases["offline-a-baseline"],provider.plan,obs,false) and
                        outcomes.inputs(records.B,phases["offline-b-baseline"],provider.plan,obs,false)) do
                        budget();ops.check();scan();assert(os.mclock()<until_time,"original offered inputs and settlements not observed before stop")
                        os.sleep(100)
                    end
                end
                if input.mode=="H11" and step.Signal=="h11-original-a-baseline" then
                    scan();assert(phases[step.Signal].tick<1800 and records.Host.latest_tick<1800,"original H11 baseline missed fixed Open boundary")
                end
            elseif step.Action=="Control" then
                assert(input.mode=="Full" and step.Role=="Host" and step.Provider=="Daybreak","unselected original control")
                local original_control
                pcall(function()
                    original_control={schemaVersion=1,step=step_number,control=step.Control,host=observed_actor("Host"),
                        sample=observed_host(),sampleStatus="last-retained-before-call; not-failure-tick",phase="caller-boundary-entered",phaseScope="provider-call-and-observation-callback"}
                    if ctx.launch_record then ctx.launch_record.daybreakControlObservation=original_control end
                end)
                local returned=ops.observe_control(step_number,step.Control,records.Host.latest_tick,step.BeforeTick)
                local receipt=connection.control(step.Control,step.BeforeTick,records.Host,input.d29.Case)
                returned(records.Host.latest_tick)
                if original_control then original_control.phase="caller-boundary-returned" end
                assert(receipt and receipt.Control==step.Control,"original control reply missing");table.insert(control_receipts,receipt)
            elseif step.Action=="Stop" then ops.stop(step.Role,step.Mode)
            else raise("unregistered original plan operation") end
        end
        return true
    end
    function provider.complete()
        assert(not verified and executed and provider.plan and finished.Host and (input.mode=="RejoinVariant" and finished.B and finished.BClean or finished.A and (input.mode=="H11" or finished.B)),"original selected roles incomplete")
        local rows=connection.closed_roles()
        for role in pairs(records) do assert(finished[role] and rows[role].cancelled==false and rows[role].timed_out==false,"original role failed or was substituted") end
        for role,r in pairs(records) do if role~="Host" and role~="Incompatible" and role~="Blank" and r.stop_mode=="Clean" then assert(r.capture_end,"original client capture footer missing") end end
        assert(records.Host.authority_end and not table.empty(worker_occurrences),"original authority/worker completion missing")
        if input.mode=="Full" then
            assert(#control_receipts==#provider.plan.ProtectedControls,"original Full control inventory incomplete")
            assert(finished.Blank and finished.BClean and finished.BCrash,"original Full role inventory incomplete")
            full_owner.read_closed(rows)
            if input.d29.Case=="FullDisplay" then
                local application=import("tools.pipeline.domains.gameplay.session.viewer_application",opt)
                provider.fullDisplayApplicationState={data=obs.data,files=full_owner.files,application_files=full_owner.application_files,
                    plan=provider.plan,paths={Plan=path.join(ctx.work_dir,"materialized-plan.json")},
                    journal={header=records.Host.authority_header,rows=obs.journal}}
                provider.fullDisplayApplication=application.retained(provider.fullDisplayApplicationState,full_owner.requestSha256,full_owner.resultSha256)
                provider.fullDisplayApplicationPins=full_public.application_pins(provider.fullDisplayApplicationState,provider.fullDisplayApplication)
            end
            provider.outcomes=full_owner.verify(input.full_oracle)
            provider.worker_sources=full_owner.workers(worker_starts,worker_stops,control_receipts)
        elseif input.mode=="EarlyMovement" then assert(early_verified())
        elseif input.mode=="OfflineLocal" or input.mode=="LaneLimit" then provider.outcomes=outcomes.verify(provider.plan,phases,records,obs)
        elseif input.mode=="RejoinVariant" then
            if input.variant=="crash-rejoin-moving-owner" then
                local native=assert(phases["replacement-retired-old-peer-before-timeout"])
                provider.outcomes=import("tools.pipeline.domains.daybreak.moving_rejoin",opt).verify(
                    provider.plan,records,phases,obs,native)
            else
                provider.outcomes=rejoin.verify(provider.plan,records,phases,obs)
            end
            provider.rejoinObservations=rejoin.native_sources(provider.plan,records,phases,obs)
            provider.rejoinObservations.FrameReference=rejoin.frame_reference(records,phases,obs)
            if input.variant=="crash-rejoin-moving-owner" then provider.rejoinObservations.MovingOwner=provider.outcomes end
            if input.variant=="crash-rejoin-inside-timeout" or input.variant=="crash-rejoin-moving-owner" then
                local a=assert(records.A,"original A missing")
                local admitted=assert(obs.admissions[a.baselineEpoch],"original A admission missing")
                assert(a.stdoutSha256 and a.sourceSha256 and a.source_file==a.capture,
                    "original closed A sources absent")
                provider.rejoinObservations.ALog={Path=a.stdout,Sha256=a.stdoutSha256}
                provider.rejoinObservations.ACapture={Path=a.capture,Sha256=a.sourceSha256}
                provider.rejoinObservations.Roles={A={Process=a.identity,Run=a.run,Session=a.session,
                    Capture=a.native_capture,Player=obs.decimal(admitted.player),Epoch=a.baselineEpoch,Attempt=a.attempt}}
            end
            provider.rejoinObservations.SchemaVersion=1
            provider.rejoinObservations.RunId=label;provider.rejoinObservations.SessionId=run
            provider.rejoinObservations.HostProcess=records.Host.identity;provider.rejoinObservations.AnchorTick=provider.plan.AnchorTick
            local old=assert(original_attempts.B).source;local replacement=assert(original_attempts.BClean).source
            assert(old.pid==records.B.pid and replacement.pid==records.BClean.pid and old.capture==records.B.native_capture and
                replacement.capture==records.BClean.native_capture,"original rejoin handle observation binding differs")
            provider.rejoinObservations.ProcessHandleObservations={Clock="windows-filetime",
                Original=old.lifetime,Replacement=replacement.lifetime,OriginalLiveness=old.observations,
                OriginalCapture=old.capture,ReplacementCapture=replacement.capture,
                OriginalTerminalSha256=records.B.terminalSha256,ReplacementTerminalSha256=records.BClean.terminalSha256}
            provider.rejoinObservations.CollectionComplete=false
            provider.rejoinObservations.ObserverStatus="unavailable; original monotonic process observations required"
            local source=path.join(ctx.work_dir,"rejoin-source-observations.json")
            obs.data.write(source,provider.rejoinObservations)
            provider.rejoinSource={path=source,sha256=hash.sha256(source):upper()}
        elseif input.mode=="Protocol" then provider.outcomes=protocol.verify(provider.plan,records,phases,obs,pins.ProtocolSha256,input.diagnosticProjectSha256) end
        local report=worker_evidence.read(records.Host,obs,worker_starts,worker_stops,records.Host.workerLog)
        assert(report and report.host.pid==records.Host.pid,"original worker lifetime Host differs")
        provider.unobservedWorkerAttempts=report.unobservedAttempts
        assert(type(report.unobservedAttempts)=="table" and #report.unobservedAttempts==0,"original worker attempts lack independent lifetime observations")
        if records.Host.birthId~=nil then assert(records.Host.birthId==report.host.birthId,"original Host birth changed") end
        records.Host.birthId=report.host.birthId
        -- The ordinary pure checker handles genuinely clean originals. Full's
        -- explicitly qualified loss is separate and retains its real nonzero OS exit.
        assert(input.mode=="Full" or #report.qualifiedFullRows==0,"unselected worker lifetime loss")
        local lifetime=worker_completion.check_lifetimes(report.workerEvidence)
        assert(lifetime.ok,"original independent worker lifetime join refused")
        provider.workerEvidence=report.workerEvidence;provider.workerHost=report.host
        provider.workerLifetimes=report.allProcesses;provider.workerLifetimeSources=report.sources
        provider.qualifiedWorkerLifetimes=report.qualifiedFullRows
        if special then assert(special.complete(rows)==true,"original selected completion unavailable") elseif input.mode~="RejoinVariant" and input.mode~="Protocol" and input.mode~="Full" then
            local common=worker_completion.check_completion({mode=input.mode,interrupted=false,sessionCancelled=ctx.cancelled(),executed=executed,verified=verified,
                plan=provider.plan,records=records,finished=finished,closedRoles=rows,workerOccurrences=worker_occurrences,workerEvidence=provider.workerEvidence})
            assert(common.ok,"original common completion projection refused")
        end
        input.verify()
        for role,r in pairs(records) do
            local original=original_launch_attempt(role,r.attempt,r.pid,r.directory,r.native_capture,true)
            assert(type(r.frameControlRequested)=="boolean" and r.frameControlRequested==original.frameControlRequested,"original collection frame-control selection differs")
            assert(hash.sha256(r.stdout):upper()==r.stdoutSha256 and hash.sha256(r.stderr):upper()==r.stderrSha256 and
                hash.sha256(r.source_file):upper()==r.sourceSha256 and
                hash.sha256(path.join(r.directory,"terminal.json")):upper()==r.terminalSha256,"original closed source changed before final collection")
        end
        for _,receipt in ipairs(control_receipts) do assert(hash.sha256(receipt.sourcePath):upper()==receipt.sha256,"original native control receipt changed") end
        for _,worker in ipairs(provider.worker_sources or {}) do assert(hash.sha256(worker.source):upper()==worker.sha256,"original native worker source changed") end
        for _,source in ipairs(provider.workerLifetimeSources or {}) do assert(hash.sha256(source.path):upper()==source.sha256,"original worker lifetime source changed") end
        if provider.rejoinSource then assert(hash.sha256(provider.rejoinSource.path):upper()==provider.rejoinSource.sha256,"original rejoin source changed") end
        obs.data.write(path.join(ctx.work_dir,"daybreak-collection.json"),{schemaVersion=1,scope=provider.scope,runId=label,sessionId=run,
            mode=input.mode,planSha256=hash.sha256(path.join(ctx.work_dir,"materialized-plan.json")):upper(),
            status="original-collection-only; independent-closed-review-required",LifetimeReview=json.purenull,SharedScopeReview=json.purenull,
            d29StartupBinding=provider.d29StartupBinding,fullDisplayApplication=provider.fullDisplayApplication,fullDisplayApplicationPins=provider.fullDisplayApplicationPins,fullReviewPlan=provider.fullReviewPlan,
            contact=provider.contactOriginals,phases=phases,records=records,workerOccurrences=worker_occurrences,workerStarts=worker_starts,workerStops=worker_stops,controls=control_receipts,workerSources=provider.worker_sources,workerHost=provider.workerHost,unobservedWorkerAttempts=provider.unobservedWorkerAttempts,workerLifetimes=provider.workerLifetimes,workerLifetimeSources=provider.workerLifetimeSources,
            qualifiedWorkerLifetimes=provider.qualifiedWorkerLifetimes,rejoinObservations=provider.rejoinObservations,rejoinSource=provider.rejoinSource,outcomes=provider.outcomes,runtimeSignals=provider.runtime_signals,requestedLabel=flags.label})
        if ctx.launch_record then
            local file=path.join(ctx.work_dir,"daybreak-collection.json")
            ctx.launch_record.daybreakEvidence={path=path.relative(file,ctx.work_dir):gsub("\\","/"),
                sha256=hash.sha256(file):upper(),status="collection-only; independent-closed-review-required",
                LifetimeReview=json.purenull,SharedScopeReview=json.purenull}
        end
        verified=true
        return true
    end
    -- Source handoff only. Launch owns its own publisher, actual native start
    -- observation and terminal receipt. Null/absent facts are not reconstructed.
    function provider.closed_collection()
        assert(verified and provider.plan,"original closed collection not verified")
        local processes={}
        for role,r in pairs(records) do
            local terminal=assert(connection.closed_roles(role)[role])
            local original=original_launch_attempt(role,r.attempt,r.pid,r.directory,r.native_capture,true)
            assert(type(r.frameControlRequested)=="boolean" and r.frameControlRequested==original.frameControlRequested,"original closed frame-control selection differs")
            assert(hash.sha256(path.join(r.directory,"terminal.json")):upper()==r.terminalSha256 and
                hash.sha256(r.stdout):upper()==r.stdoutSha256 and hash.sha256(r.stderr):upper()==r.stderrSha256 and
                hash.sha256(r.source_file):upper()==r.sourceSha256,"original closed source changed before publisher handoff")
            table.insert(processes,{role=role,attempt=r.attempt,identity=r.identity,pid=r.pid,birthId=r.birthId,
                nativeCapture=r.native_capture,frameControlRequested=r.frameControlRequested,stop=r.stop_mode,stopDiagnostics=r.stop,
                exit=terminal.code,stdout=r.stdout,stderr=r.stderr,trace=r.capture,
                authority=role=="Host" and r.authority or nil,terminalSha256=r.terminalSha256,
                stdoutSha256=r.stdoutSha256,stderrSha256=r.stderrSha256,sourceSha256=r.sourceSha256,
                startedAt=json.purenull})
        end
        for _,source in ipairs(provider.workerLifetimeSources or {}) do assert(hash.sha256(source.path):upper()==source.sha256,"original worker lifetime source changed before handoff") end
        if provider.rejoinSource then assert(hash.sha256(provider.rejoinSource.path):upper()==provider.rejoinSource.sha256,"original rejoin observation source changed before handoff") end
        local closed={schemaVersion=1,subject=stock.Subject,runId=label,sessionId=run,mode=input.mode,
            scope=provider.scope,evidenceLayer="collection-only; independent-closed-review-required",
            materializedPlanSha256=hash.sha256(path.join(ctx.work_dir,"materialized-plan.json")):upper(),
            anchorTick=provider.plan.AnchorTick,anchorSourceTick=provider.plan.AnchorSourceTick,
            anchorLeadTicks=provider.plan.AnchorLeadTicks,processes=processes,
            phases=phases,controls=control_receipts,workerSources=provider.worker_sources,
            workerHost=provider.workerHost,unobservedWorkerAttempts=provider.unobservedWorkerAttempts,workerLifetimes=provider.workerLifetimes,workerLifetimeSources=provider.workerLifetimeSources,qualifiedWorkerLifetimes=provider.qualifiedWorkerLifetimes,
            variant=input.variant,variantRegistrySha256=flags["variant-registry-sha256"],rejoinObservations=provider.rejoinObservations,rejoinSource=provider.rejoinSource,d29StartupBinding=provider.d29StartupBinding,
            fullDisplayApplication=provider.fullDisplayApplication,fullDisplayApplicationPins=provider.fullDisplayApplicationPins,fullReviewPlan=provider.fullReviewPlan,
            LifetimeReview=json.purenull,SharedScopeReview=json.purenull}
        if special then return special.closed(closed) end
        return closed
    end
    function provider.drain_workers()
        local rows=connection.closed_roles()
        if not records.Host then workers_drained=true;return true end
        local host=assert(rows.Host)
        for key,start in pairs(worker_starts) do
            local stop=worker_stops[key]
            assert(stop and stop.sequence>start.sequence and stop.clean==true or input.mode=="Full" and full_module.interrupted(start,stop,obs),"original native worker shutdown missing or unqualified")
        end
        local checked=worker_completion.check_teardown({hostPresent=true,hostAccounting=host})
        assert(checked.ok,"original Host-owned worker tree did not drain")
        workers_drained=true;return true
    end
    function provider.release()
        local failures={}
        if not workers_drained then table.insert(failures,"original worker closure remains unconfirmed") end
        local function attempt(name,operation)
            local ok,result=pcall(operation)
            if not ok or result~=true then table.insert(failures,name) end
        end
        -- Each existing owner must receive cleanup even when another owner
        -- refuses. Each operation retains its own original custody guards.
        if full_owner then attempt("original Full data cleanup unresolved",full_owner.abort) end
        attempt("original observation handle closure unresolved",obs.close)
        attempt("original private connection cleanup unresolved",connection.release)
        ctx.daybreak_release_result={complete=#failures==0,failures=failures}
        assert(#failures==0,table.concat(failures,"; "))
        if special and special.released then assert(special.released()==true,"selected source release incomplete") end
        return true
    end
    return provider
end
function prepare(ctx,input,flags,deadline)
    return prepare_owned(ctx,input,flags,deadline)
end
function prepare_trial(ctx,input,flags,deadline,data)
    local special=import("tools.pipeline.domains.daybreak.trial_startup",{rootdir=ctx.root,anonymous=true}).prepare_trial(ctx,input,flags,deadline,data)
    return prepare_owned(ctx,input,flags,deadline,data,special)
end
function prepare_contact(ctx,input,flags,deadline,data)
    local special=import("tools.pipeline.domains.daybreak.contact_startup",{rootdir=ctx.root,anonymous=true}).prepare_contact(ctx,input,flags,deadline,data)
    return prepare_owned(ctx,input,flags,deadline,data,special)
end
