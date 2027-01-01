local path_guard=import("path_guard",{rootdir=os.scriptdir(),anonymous=true})
-- Repository-owned connection/admission provider. Hook inputs remain opaque pinned data, never executable code.
local pcall=import("lib.lua.pcall",{anonymous=true})
local json=import("core.base.json",{anonymous=true})
local attempts={Host=1,Blank=1,A=1,B=1,BClean=2,BCrash=3,Incompatible=1}
local function pin(v) return type(v)=="string" and #v==64 and v:match("^[0-9A-F]+$")~=nil end
local function ordinary(file)
    assert(path.is_absolute(file) and not file:find("%z") and not file:find("$(",1,true),"nonordinary provider path")
    for piece in file:gmatch("[^/\\]+") do assert(piece~=".." and piece~=".","nonordinary provider component") end
    path_guard.check(file,"redirected provider path")
    return file
end
-- The one planned quit before a first baseline (WS-184). The reviewed plan
-- marks exactly that Stop step. Every other client leave still needs a baseline,
-- and status.stop_failure then requires the pending-connection request and the
-- matching disconnect from the client itself.
function pending_quit(plan,step,role)
    if not (step and step.PendingConnection==true and step.Action=="Stop" and step.Mode=="Clean" and
        step.Role==role and (role=="A" or role=="B")) then return false end
    local marked=0
    for _,row in ipairs(plan and plan.Steps or {}) do if row.PendingConnection~=nil then marked=marked+1 end end
    return marked==1
end
-- The client's exit is what the 10 s connection limit bounds (WS-184). It is timed
-- when this role's own stop request first sees exit.json, never from the stop's
-- later return, which also counts launcher work. A missing exit time fails.
function pending_exit_check(times)
    assert(times.exitedMs and times.exitedMs-times.releasedMs<10000 and times.stopReturnedMs-times.provisionedMs<60000,
        "pending connection quit missed the connection or token limit")
end
-- The planned replacement is timed, so it never falls back to the complete check
-- inside its window, and an EarlyMovement proof needs each role image held. Both
-- need ordinary roles: refuse before any role starts when no holder can exist,
-- and before the replacement when the hold from B is gone.
function replacement_hold(mode,role,unavailable,holding)
    if mode~="RejoinVariant" and mode~="EarlyMovement" then return end
    assert(not unavailable,mode.." needs a role input holder: "..tostring(unavailable))
    assert(role~="BClean" or holding,"replacement has no role input hold from B")
end
-- Fixed public preparation categories only; never retain exception/input content.
-- WS-169: opt-in for one EarlyMovement run, where both players ask for one display name.
function same_name_arguments(selected,paired,work_dir,record)
    if not selected then return {} end
    assert(selected=="1" and paired,"invalid ordinary diagnostic opt-in")
    local file=path.join(work_dir,"requested-profiles.json")
    assert(not os.exists(file),"original role output already exists")
    local profiles={}
    for player=1,2 do profiles[player]={PlayerId=player,RequestedDisplayName="Alex"} end
    io.writefile(file,json.encode({SchemaVersion=1,Profiles=profiles},{pure=true}),{encoding="binary"})
    if record then record.requestedProfilesSha256=hash.sha256(file):upper() end
    return {"--requested-profiles",file}
end

local function preparation_stage(ctx,stage)
    if ctx.launch_record then ctx.launch_record.daybreakPreparation={stage=stage,status="entered"} end
end
-- A preparation failure keeps its first fixed code (WS-235). Later errors never replace it.
local function keep_cause(ctx,cause)
    local record=ctx.launch_record
    if record then
        record.failureCode=record.failureCode or
            import("tools.pipeline.domains.launch.reason",{rootdir=ctx.root,anonymous=true}).code(ctx.launch_failure or cause)
    end
end
-- The selected hook is a dependency pin, never code loaded from a parameter.
-- Every mode imports the fixed provider, so every mode binds the reviewed pin to
-- the file that runs (WS-226).
function bound_hook(ctx,selected_hook,hook_pin)
    preparation_stage(ctx,"fixed-hook-binding")
    preparation_stage(ctx,"fixed-hook-imported-path")
    local imported=ordinary(path.join(ctx.root,"tools/pipeline/domains/daybreak/connection.lua"))
    preparation_stage(ctx,"fixed-hook-selected-path")
    local selected=ordinary(path.absolute(selected_hook,ctx.root))
    preparation_stage(ctx,"fixed-hook-path-match")
    assert(selected==imported,
        "reviewed hook must bind the actual installed portable connection provider")
    preparation_stage(ctx,"fixed-hook-pin-shape")
    assert(pin(hook_pin),
        "reviewed hook must bind the actual installed portable connection provider")
    preparation_stage(ctx,"fixed-hook-digest")
    assert(hash.sha256(imported):upper()==hook_pin,
        "reviewed hook must bind the actual installed portable connection provider")
    if ctx.launch_record then
        ctx.launch_record.providerHook={path="tools/pipeline/domains/daybreak/connection.lua",sha256=hook_pin,
            semantics="fixed imported provider dependency; parameter is never evaluated"}
    end
end
local function prepare_owned(ctx,input,flags,deadline,data,special)
    preparation_stage(ctx,"primary-context")
    assert(ctx.host=="windows" and not ctx.offline and not ctx.slot and type(deadline)=="number","ordinary Windows primary session required")
    preparation_stage(ctx,"module-imports")
    local opt={rootdir=ctx.root,anonymous=true}
    local core=import("tools.pipeline.core.data",opt)
    local native=import("tools.pipeline.domains.launch.process",opt)
    local build=import("tools.pipeline.core.build",opt)
    preparation_stage(ctx,"platform-environment")
    local e=native.environment(ctx)
    -- Match Windows environment names before any selected child or provisioning.
    local deadline_capture=input.deadlineCapture
    local function deadline_environment_guard(values)
        assert(type(values)=="table","original process environment unavailable")
        local mixed={WRECKSHOP_H11_SELECTION=true,WRECKSHOP_CONTACT_DENIAL_SELECTION=true,
            WRECKSHOP_ORDINARY_FULL_SELECTION=true,WRECKSHOP_FRAME_CONTROL=true,WRECKSHOP_PAIRED_READY=true,
            WRECKSHOP_LOCAL_QUALIFICATION=true,WRECKSHOP_PHASE_TIMING=true,WRECKSHOP_LIVE_UPDATE_TIMING=true}
        for key in pairs(values) do
            assert(type(key)=="string","invalid process environment key")
            local upper=key:upper()
            assert(upper~="WRECKSHOP_PROTOCOL_DEADLINE_SELECTION","deadline selection must originate in the original Host request")
            if deadline_capture then
                assert(not mixed[upper] and not upper:match("^WRECKSHOP_.*_SELECTION$"),
                    "deadline selection conflicts with an inherited, base or package setup")
            end
        end
    end
    deadline_environment_guard(os.getenvs());deadline_environment_guard(e.envs)
    if deadline_capture then
        assert(input.mode=="Protocol" and flags.mode=="Protocol" and not special and not input.trialImages and
            not input.trialRoute and not input.trialRoot and e.compact_role_publication_sha256==nil and
            ctx.host=="windows" and ctx.target=="windows" and ctx.host_arch=="x86_64" and
            ctx.target_arch=="x86_64" and ctx.can_execute==true and not ctx.slot and not ctx.data_root and not ctx.offline and
            ctx.select_steady_initial_windows==nil and ctx.open_selected_steady_pair==nil,
            "deadline selection requires the sole ordinary Protocol route")
        for _,key in ipairs({"H11StartupSelection","H11StartupSelectionSha256","H11StartupSelectionFile",
            "D29StartupSelection","D29StartupSelectionSha256","D29StartupSelectionFile",
            "ContactDenialSetupReview","ContactDenialSetupSha256","ContactDenialSetupFile",
            "TrialProfile","TrialMismatchSha256","TrialMismatchReleaseSha256"}) do
            assert(input.pins[key]==nil,"deadline selection conflicts with another selected setup")
        end
        for _,key in ipairs({"ordinary-full-fixture-sha256","contact-denial-fixture-sha256",
            "variant","variant-registry-file","variant-registry-sha256","trial-mode"}) do
            assert(flags[key]==nil,"deadline selection conflicts with another selected route")
        end
    end
    local public=import("tools.pipeline.domains.launch.public",opt)
    local compact_pin=e.compact_role_publication_sha256
    local function verify_role_selection()
        assert(e.compact_role_publication_sha256==compact_pin and
            flags["compact-role-publication-sha256"]==compact_pin and
            input.compactRolePublicationSha256==compact_pin and
            input.pins.CompactRolePublicationSha256==compact_pin,
            "original explicit role publication selection changed")
        if compact_pin then
            assert(pin(compact_pin) and input.mode=="EarlyMovement" and not special and not input.trialImages and not input.trialRoute and
                input.mode~="Protocol","compact publication does not supply selected trial or incompatible roles")
            local root=path.join(e.output,"live","compact-dev")
            local selected=public.images(e)
            assert(selected.server==path.join(root,"server","wreckshop"..e.suffix) and
                selected.client==path.join(root,"client","wreckshop"..e.suffix) and
                selected.worker==path.join(root,"server","wreckshop-worker"..e.suffix),
                "explicit compact publication differs from platform-owned images")
        end
    end
    verify_role_selection()
    local unheld=import("tools.pipeline.domains.build.private_files",opt).holder_unavailable(e)
    if unheld and ctx.launch_record then ctx.launch_record.roleInputHold={status="unavailable",reason=unheld} end
    replacement_hold(input.mode,nil,unheld)
    local function role_image_hash(file)
        if e.role_hash_image then
            assert(ctx._launch_environment==e and e.role_hash_image==e.image,
                "original prepared role hashing owner changed")
            return e.files.file_hash(file)
        end
        return hash.sha256(file):upper()
    end
    preparation_stage(ctx,"reviewed-package-pins")
    local pins=input.pins
    assert(type(input.frame_control_requested)=="boolean","original Launch frame-control selection is absent or untyped")
    assert(pin(pins.PrivateHelperSha256) and core.is_object(pins.RoleBuildSha256),"independently reviewed native helper/package pins required")
    preparation_stage(ctx,"public-input-recheck")
    input.verify()
    preparation_stage(ctx,"mode-selection")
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
    bound_hook(ctx,flags["connection-hooks"],pins.HookSha256)
    assert(special or input.mode=="Full" or input.mode=="EarlyMovement" or input.mode=="H11" or input.mode=="OfflineLocal" or input.mode=="LaneLimit" or input.mode=="RejoinVariant" or input.mode=="Protocol" or input.mode=="PendingConnection" or input.mode=="Steady","held or unreviewed session selection")
    preparation_stage(ctx,"inherited-selection-check")
    for _,field in ipairs({"WRECKSHOP_ORDINARY_FULL_SELECTION","WRECKSHOP_CONTACT_DENIAL_SELECTION","WRECKSHOP_H11_SELECTION"}) do
        assert(not os.getenv(field),"inherited fixture selection conflicts with original setup")
    end
    if input.mode=="H11" then
        import("tools.pipeline.domains.launch.status",opt).h11_selection(pins.H11StartupSelection,pins,core)
        assert(os.getenv("WRECKSHOP_LIVE_UPDATE_TIMING")=="1" and not os.getenv("WRECKSHOP_FRAME_CONTROL"),"original H11 timing selection differs")
    end
    preparation_stage(ctx,"role-image-check")
    local images,requests,records,finished={}, {},{},{}
    local original_attempts={}
    for _,row in ipairs(pins.RoleArtifacts) do
        assert(row.Role=="server" or row.Role=="client" or row.Role=="worker","unrelated role artifact")
        assert(not images[row.Role] and row.Sha256==pins.ArtifactSha256[row.Role] and type(row.Path)=="string" and
            not path.is_absolute(row.Path),"ambiguous original role image")
        images[row.Role]=ordinary(input.trialImages and assert(input.trialImages[row.Role]) or path.absolute(row.Path,ctx.root))
        assert(os.isfile(images[row.Role]) and role_image_hash(images[row.Role])==row.Sha256,"changed original role image")
    end
    assert(images.server and images.client and images.worker and path.directory(images.server)==path.directory(images.worker),"original role image set incomplete")
    preparation_stage(ctx,"role-package-check")
    for _,name in ipairs({"server","client"}) do
        assert(pin(pins.RoleBuildSha256[name]),"original package receipt pin missing")
        local bound=build.private_role(ctx,e,images[name],pins.PrivateHelperSha256)
        assert(bound.receiptSha256==pins.RoleBuildSha256[name],"original package receipt differs")
    end
    preparation_stage(ctx,"stage-binding")
    local run_root=path.directory(path.absolute(flags["pins-file"],ctx.root))
    local stage=ordinary(input.trialRoot and path.join(input.trialRoot,"stage") or path.join(run_root,"stage"))
    local manifest=path.join(stage,"stage.json")
    assert(os.isdir(stage) and os.isfile(manifest) and hash.sha256(manifest):upper()==pins.StageManifestSha256,"original staged setup changed")
    local source_pins=import("tools.pipeline.domains.launch.pins",opt)
    local packages=import("tools.pipeline.domains.launch.stage",opt)
    local role_paths={}
    for name,file in pairs(input.trialImages or public.images(e)) do
        assert(images[name]==file,"role path differs from original platform-owned publication")
        role_paths[name]=path.relative(file,ctx.root):gsub("\\","/")
    end
    -- Imported only for the mode that moves its stage check out of a window.
    local rejoin_hold=input.mode=="RejoinVariant" and import("tools.pipeline.domains.daybreak.rejoin_window",opt).open(
        import("tools.pipeline.domains.build.private_files",opt),e,input.mode) or nil
    local staged
    local function verify_stage(client_last)
        local checked=source_pins.verify_stage(ctx.root,manifest,role_paths,public.stage_target(e),input.trialRoute,role_image_hash,input.compactRolePublicationSha256)
        assert(checked.ManifestSha256==pins.StageManifestSha256,"original stage receipt changed")
        staged=checked.Files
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
        if client_last then
            assert(input.mode=="EarlyMovement" and not special,"unselected release package join")
            -- Keep the release's LAST client observation fresh: perform the
            -- same complete server/client package checks with client last,
            -- instead of checking client, server, then client again.
            local server=build.private_role(ctx,e,images.server,checked.PrivateHelper.sha256)
            local client=build.private_role(ctx,e,images.client,checked.PrivateHelper.sha256)
            assert(server.receiptSha256==checked.PrivateHelper.server and
                client.receiptSha256==checked.PrivateHelper.client and
                server.sha256==checked.PrivateHelper.sha256 and client.sha256==server.sha256,
                "original release package or helper differs")
            return {sha256=client.sha256,client=client.receiptSha256,server=server.receiptSha256}
        end
        return packages.package_identity(ctx,e,images,checked.PrivateHelper)
    end
    local original_verify=input.verify
    input.verify=function(client_last)
        local function cheap() verify_role_selection();original_verify() end
        local function full() cheap();return verify_stage(client_last) end
        if rejoin_hold then return rejoin_hold.verify(cheap,full) end
        return full()
    end
    input.verify()
    preparation_stage(ctx,"scenario-check")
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
    preparation_stage(ctx,"capture-allocation")
    local frame_root=ordinary(path.join(ctx.work_dir,"frames"));assert(not os.exists(frame_root));os.mkdir(frame_root)
    preparation_stage(ctx,"observation-imports")
    local obs=import("tools.pipeline.domains.daybreak.observations",opt).open(ctx,core,data)
    local visual=import("tools.pipeline.domains.daybreak.frames",opt)
    local outcomes=import("tools.pipeline.domains.daybreak.outcomes",opt)
    local rejoin=import("tools.pipeline.domains.daybreak.rejoin",opt)
    local protocol=import("tools.pipeline.domains.daybreak.protocol",opt)
    local session_order=import("tools.pipeline.domains.daybreak.session_order",opt)
    local worker_completion=import("tools.pipeline.domains.daybreak.worker_completion",opt)
    local worker_evidence=import("tools.pipeline.domains.daybreak.worker_evidence",opt)
    local barrier_evidence=import("tools.pipeline.domains.daybreak.barrier_evidence",opt)
    preparation_stage(ctx,"connection-setup")
    local hostless=input.mode=="PendingConnection"
    -- The steady two-client run (WS-063, WS-090): no framebuffer or frame control.
    local steady=input.mode=="Steady" and import("tools.pipeline.domains.daybreak.steady_startup",opt) or nil
    local protocol_incompatible,protocol_incompatible_binding
    -- WS-266: the first start of an image can take many seconds in process
    -- creation. Start the client and the worker once each, refused by their
    -- argument parsers before any window or role code, each under its own limit,
    -- before a token or a tick window exists. No later limit is longer.
    do
        local function start_once(name,image,argument,usage,envs)
            deadline_environment_guard(os.getenvs());deadline_environment_guard(e.envs);deadline_environment_guard(envs)
            local started=os.mclock()
            local ran,row=pcall(native.run,ctx,{argv={image,argument},cwd=ctx.work_dir,envs=envs,
                dir=path.join(ctx.work_dir,name.."-start"),
                timeout_ms=math.max(1,math.min(60000,math.floor(deadline-started))),deadline=deadline,
                allow_failure=true})
            if ctx.launch_record then ctx.launch_record[name.."StartMs"]=os.mclock()-started end
            -- A cancellation or an ended session keeps its own failure.
            assert(not ctx.cancelled() and os.mclock()<deadline,"original session cancelled or deadline elapsed")
            if not (ran and row.code==1 and row.stderr:find(usage,1,true)) then
                ctx.launch_failure=name.." image not ready"
                raise(ctx.launch_failure)
            end
        end
        local function bound_envs(name)
            local bound=build.private_role(ctx,e,images[name],pins.PrivateHelperSha256)
            assert(bound.receiptSha256==pins.RoleBuildSha256[name],"original role package changed")
            return bound.envs
        end
        start_once("client",images.client,"--join","usage: wreckshop --join",bound_envs("client"))
        -- The Host starts the worker, so it gets the server's role environment.
        if not hostless then
            local envs=bound_envs("server")
            assert(role_image_hash(images.worker)==pins.ArtifactSha256.worker,"changed original role image")
            start_once("worker",images.worker,"--start-check","usage: wreckshop-worker",envs)
        end
        if input.mode=="Protocol" then
            protocol_incompatible=ordinary(path.join(e.role_root,"client","wreckshop-client-incompatible"..e.suffix))
            assert(os.isfile(protocol_incompatible) and role_image_hash(protocol_incompatible)==input.incompatible,"original incompatible image pin differs")
            protocol_incompatible_binding=build.private_role(ctx,e,protocol_incompatible,pins.PrivateHelperSha256)
            start_once("incompatible",protocol_incompatible,"--join","usage: wreckshop --join",protocol_incompatible_binding.envs)
        end
    end
    -- No token is issued or older than this.
    local provisioned_ms=os.mclock()
    local connection=import("tools.pipeline.domains.daybreak.connection",opt).open(ctx,e,images.server,pins.PrivateHelperSha256,deadline,
        {image=pins.ArtifactSha256.server,receipt=pins.RoleBuildSha256.server,exercise=input.mode=="Full" and input.d29.Case or nil})
    local paired=input.mode=="EarlyMovement" and not special
    -- Imported only here: case-owned roots for other modes hold no early_ticket.
    local early=input.mode=="RejoinVariant" and import("tools.pipeline.domains.daybreak.early_ticket",opt) or nil
    local replacement=early and early.slot(input.mode) or nil
    -- With no Host nothing else deletes the provisioned credentials, so this run
    -- removes them itself and proves it, on success and on failure.
    local credentials_removed,released=false,false
    local function prove_credentials_removed()
        for _,name in ipairs({"server.bin","client-0.token","client-1.token","tickets.list"}) do
            local file=path.join(connection.directory,name)
            assert(not os.exists(file) and not os.islink(file),"pending connection credential remains")
        end
        credentials_removed=true
        if ctx.launch_record then ctx.launch_record.pendingConnectionCredentials="removed" end
        return true
    end
    assert(not os.getenv("WRECKSHOP_PAIRED_READY"),"inherited paired readiness selection refused")
    local paired_owner
    local provider={images=images,scope=special and special.scope or ({Full="windows-live-full",H11="windows-live-h11",EarlyMovement="windows-live-early-movement",OfflineLocal="windows-live-offline-local",LaneLimit="windows-live-lane-limit",PendingConnection="windows-live-pending-connection",Steady="windows-live-steady",RejoinVariant="windows-live-rejoin-variants",Protocol="windows-live-protocol"})[input.mode]}
    if input.mode=="Protocol" then
        provider.incompatible=assert(protocol_incompatible,"original incompatible readiness missing")
        assert(os.isfile(provider.incompatible) and role_image_hash(provider.incompatible)==input.incompatible,"original incompatible image pin differs")
        provider.incompatible_binding=build.private_role(ctx,e,provider.incompatible,pins.PrivateHelperSha256)
        assert(provider.incompatible_binding.receiptSha256==protocol_incompatible_binding.receiptSha256 and
            provider.incompatible_binding.sha256==protocol_incompatible_binding.sha256,"original incompatible readiness package changed")
    end
    provider.paired_readiness=paired
    -- PRIVATE WS-310 producer: requires the jointly reviewed capture/session and native changes.
    local deadline_coverage=false
    local function deadline_host_environment(role,attempt,env,argv,cwd,trace,quit,bound,expected_endpoint)
        local field="WRECKSHOP_PROTOCOL_DEADLINE_SELECTION"
        deadline_environment_guard(os.getenvs());deadline_environment_guard(e.envs);deadline_environment_guard(env)
        if not deadline_capture then return end
        assert(input.mode=="Protocol" and flags.mode=="Protocol" and not special and not compact_pin and not input.trialImages and
            ctx.host=="windows" and ctx.target=="windows" and ctx.host_arch=="x86_64" and ctx.target_arch=="x86_64" and
            ctx.can_execute==true and not ctx.slot and not ctx.data_root and not ctx.offline,
            "deadline selection requires the original ordinary Windows x64 Protocol route")
        if role~="Host" then
            if role=="A" then assert(deadline_coverage,"fixed deadline capture does not cover the materialized anchor") end
            return
        end
        input.verify()
        local selection=assert(deadline_capture.selection)
        assert(core.is_object(selection) and selection==pins.ProtocolDeadlineSelection and
            deadline_capture.reviewSha256==pins.ProtocolDeadlineSelectionSha256 and
            deadline_capture.pinsSha256==input.pinsSha256,"deadline capture handoff differs from verified session pins")
        local function positive(v) return type(v)=="number" and v>0 and v%1==0 and v<=9007199254740991 end
        assert(attempt==1 and not requests.Host and stock.Experience=="movement" and #argv==5 and argv[1]==images.server and
            argv[2]=="--host" and argv[3]=="movement" and argv[4]==expected_endpoint and type(expected_endpoint)=="string" and #expected_endpoint>0 and argv[5]==connection.directory and
            cwd==path.join(stage,"movement") and trace==path.join(ctx.work_dir,"Host.trace.jsonl") and
            quit==path.join(connection.directory,"Host.quit"),"deadline Host allocation or ordinary argv differs")
        ordinary(ctx.work_dir);ordinary(cwd);ordinary(connection.directory);ordinary(trace);ordinary(quit)
        local session_leaf=path.filename(connection.directory)
        assert(session_leaf:match("^connect%-live%-[0-9a-f]+$") and #session_leaf==45 and
            path.directory(connection.directory)==path.join(ctx.work_dir,"connection-work/.data/tmp") and
            not os.exists(trace) and not os.exists(quit),"deadline Host trace/session custody differs")
        assert(selection.SchemaVersion==1 and selection.Kind=="SupervisedProtocolDeadlineCapture" and
            selection.Mode=="Protocol" and selection.Role=="Host" and selection.Attempt==1 and
            selection.StageRun==path.filename(run_root) and path.directory(stage)==run_root and
            positive(run) and positive(captures.Host) and
            selection.ServerSha256==pins.ArtifactSha256.server and role_image_hash(images.server)==selection.ServerSha256 and
            bound.receiptSha256==selection.ServerBuildSha256 and bound.receiptSha256==pins.RoleBuildSha256.server and
            provider.incompatible_binding.receiptSha256==selection.IncompatibleBuildSha256 and
            provider.incompatible_binding.sha256==pins.PrivateHelperSha256 and bound.sha256==pins.PrivateHelperSha256 and selection.IncompatibleSha256==input.incompatible and
            role_image_hash(provider.incompatible)==selection.IncompatibleSha256 and
            selection.SourceSha256==pins.SourceSha256 and selection.ScenarioSha256==pins.ScenarioSha256 and
            selection.HookSha256==pins.HookSha256 and pin(deadline_capture.reviewSha256) and pin(input.pinsSha256),
            "deadline selected publications or source bindings differ")
        assert(positive(selection.FirstTick) and positive(selection.LastTick) and
            selection.LastTick-selection.FirstTick>=2 and selection.LastTick-selection.FirstTick<=15 and
            positive(selection.MaxPoints) and selection.MaxPoints<=512 and
            selection.FirstAnchorOffset==61 and selection.LastAnchorOffset==63,
            "deadline absolute window or point budget differs")
        local wire={SchemaVersion=1,Kind="SupervisedProtocolDeadlineCapture",Mode="Protocol",Role="Host",Attempt=1,
            StageRun=selection.StageRun,Run=run,Session=run,HostProcess=captures.Host,
            FirstTick=selection.FirstTick,LastTick=selection.LastTick,MaxPoints=selection.MaxPoints,
            ServerSha256=selection.ServerSha256,SourceSha256=selection.SourceSha256,
            ScenarioSha256=selection.ScenarioSha256,HookSha256=selection.HookSha256,
            ReviewSha256=deadline_capture.reviewSha256,PinsSha256=input.pinsSha256}
        local encoded=json.encode(wire,{pure=true});assert(#encoded<=4096,"deadline Host wire exceeds its closed bound")
        env[field]=encoded
    end
    -- Supplied only by the trusted launcher for the announced PairPermitF run.
    -- This fixed creation tag is not an environment, argv or file-based selector.
    local initial_window_selector=ctx.select_steady_initial_windows
    if initial_window_selector~=nil then
        assert(input.mode=="Steady" and not special and type(initial_window_selector)=="function",
            "original Steady initial-window selection differs")
        assert(ctx.open_selected_steady_pair==nil,"initial and mounted Steady routes cannot be combined")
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
    -- WS-309 draft: fixed first-cause projection, never a new admission check.
    local function protocol_failure(predicate,name,role,attempt,pid,capture,limit,cutoff,wait_deadline,selected,decision_tick,compared_ms)
        pcall(function()
            local failure_observed_ms=compared_ms or os.mclock()
            local record=ctx.launch_record
            if ctx.launch_failure~=nil or type(record)~="table" or debug.getmetatable(record)~=nil or record.providerFailure~=nil or record.failureCode~=nil or
                record.primaryFailure~=nil then return end
            local codes={
                ["protocol-cutoff-without-event"]="protocol-refusal-missed-original-b-cutoff",
                ["protocol-wait-expired"]="original-protocol-refusal-wait-expired",
                ["protocol-continuity-exhausted"]="protocol-refusal-left-no-original-a-continuity-window"}
            local code=assert(codes[predicate])
            local function natural(v) return type(v)=="number" and v>=0 and v<=9007199254740991 and v%1==0 end
            local function clock(v) return type(v)=="number" and v>=0 and v<math.huge end
            local function bounded(v,n) return type(v)=="string" and #v>0 and #v<=n and v:match("^[%w._-]+$") end
            local function relative(v)
                if type(v)~="string" or #v==0 or #v>512 or path.is_absolute(v) or
                    not v:match("^[%w._/-]+$") then return false end
                for part in v:gmatch("[^/]+") do if part=="." or part==".." then return false end end
                return true
            end
            local continuity=predicate=="protocol-continuity-exhausted"
            assert(input.mode=="Protocol" and not special and limit==deadline and clock(deadline) and natural(cutoff))
            assert(bounded(label,128) and natural(run) and run>0)
            assert((continuity and ((name=="protocol-host-after" and role=="Host") or
                (name=="protocol-a-after" and role=="A"))) or
                (not continuity and name=="protocol-refusal" and role=="Incompatible"))
            local r=assert(records[role]);assert(r.attempt==attempt and r.pid==pid and r.native_capture==capture)
            local registered=assert(provider.plan.Signals["b-first-join"])
            assert(cutoff==registered.ByTick)
            if continuity then assert(wait_deadline==nil and selected==phases["protocol-refusal"])
            else
                local signal=assert(provider.plan.Signals[name])
                assert(signal.Kind=="ProtocolRefusal" and signal.SourceRole==role and signal.ByTick==cutoff and
                    clock(wait_deadline) and wait_deadline<=deadline)
            end
            local function actor(which)
                local a=observed_actor(which);assert(type(a)=="table" and a.role==which)
                local source=assert(original_attempts[which] and original_attempts[which].source)
                assert(natural(a.attempt) and a.attempt>0 and natural(a.pid) and a.pid>0 and a.pid<=4294967295 and
                    natural(a.identity) and a.identity==captures[which] and
                    type(a.capture)=="string" and #a.capture==32 and a.capture:match("^%x+$") and
                    source.capture==a.capture and source.role==which and source.attempt==a.attempt and (source.pid==nil or source.pid==a.pid))
                return {role=which,attempt=a.attempt,pid=a.pid,capture=a.capture,identity=a.identity}
            end
            local host=actor("Host");local requested=actor(role);local candidate=actor("Incompatible")
            local function retained(row)
                if row==nil or row==json.purenull then return json.purenull end
                assert(type(row)=="table" and natural(row.tick) and natural(row.sequence) and
                    obs.journal[row.sequence]==row and type(row.originalRaw)=="string" and
                    row.originalRef==records.Host.authority..":"..(row.sequence+1))
                local source=path.relative(records.Host.authority,ctx.work_dir):gsub("\\","/")
                assert(relative(source))
                local digest=obs.digest(row.originalRaw);assert(pin(digest))
                return {tick=row.tick,sequence=row.sequence,line=row.sequence+1,source=source,
                    ref=source..":"..(row.sequence+1),retainedRawSha256=digest,
                    status="original-retained; sample-time-unavailable"}
            end
            local latest=records.Host.latest_tick;assert(latest==nil or natural(latest))
            local host_sample=retained(latest and obs.commits[latest])
            if host_sample~=json.purenull then assert(host_sample.tick==latest) end
            local selected_sample=retained(selected)
            if selected~=nil then assert(selected.kind=="protocolRefused") end
            local issued=records.Incompatible.issuedEvidenceId
            if issued~=nil then assert(type(issued)=="string" and #issued==38 and issued:match("^issue%-[0-9a-f]+$")) end
            local verdict=r.stop and r.stop.verdict
            if verdict~="client-local-disconnect" and verdict~="crash-exit" then verdict=json.purenull end
            local now=failure_observed_ms;assert(clock(now) and (predicate=="protocol-wait-expired" and compared_ms~=nil or predicate~="protocol-wait-expired" and compared_ms==nil) and (predicate~="protocol-wait-expired" or now>=wait_deadline) and (predicate=="protocol-wait-expired" or natural(decision_tick) and decision_tick>=cutoff))
            local row={schemaVersion=1,phase="verify-role-barrier",barrier=name,mode="Protocol",
                predicate=predicate,runId=label,run=run,session=run,actor=requested,host=host,candidate=candidate,
                ownerState={latestKnownHostTick=latest or json.purenull,stopPresent=r.stop~=nil,stopVerdict=verdict or json.purenull,
                    admissionPresent=r.baselineEpoch~=nil and obs.admissions[r.baselineEpoch]~=nil,
                    selectedEventPresent=selected~=nil,issuedEvidenceId=issued or json.purenull},
                limits={tick=cutoff,comparison="lt",observedComparisonTick=decision_tick or json.purenull,wallDeadlineMs=wait_deadline or json.purenull,
                    sessionDeadlineMs=deadline,continuityLeadTicks=continuity and 6 or json.purenull},
                clock={source="xmake-os.mclock-ms",failureObservedMs=now,
                    sampleKind=predicate=="protocol-wait-expired" and "wait-comparison" or "failed-decision-reporter-entry"},
                hostSample=host_sample,selectedSample=selected_sample,
                hostSampleStatus=host_sample==json.purenull and "unavailable" or "last-retained; sample-time-unavailable",
                selectedSampleStatus=selected_sample==json.purenull and "unavailable" or "original-retained; sample-time-unavailable"}
            -- Refuse a replaced/metatable destination before either ordinary table store.
            if ctx.launch_record~=record or debug.getmetatable(record)~=nil or ctx.launch_failure~=nil or
                record.providerFailure~=nil or record.failureCode~=nil or record.primaryFailure~=nil then return end
            record.providerFailure=row;record.failureCode=code
        end)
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
    -- The callee supplies only a fixed failed-decision enum; never inspect its exception.
    local function full_retirement_failure(predicate,name,role,attempt,pid,capture,limit,selected)
        pcall(function()
            local failure_observed_ms=os.mclock()
            local record=ctx.launch_record
            if ctx.launch_failure~=nil or type(record)~="table" or debug.getmetatable(record)~=nil or
                record.providerFailure~=nil or record.failureCode~=nil or record.primaryFailure~=nil then return end
            local codes={
                ["full-retirement-missing"]="original-full-peer-retirement-missing",
                ["full-retirement-tuple"]="original-full-stop-retirement-tuple-differs",
                ["full-crash-timeout-evidence"]="original-full-peer-expiry-deadline-evidence-differs",
                ["full-retirement-ambiguous"]="ambiguous-original-full-occurrence"}
            local code=assert(codes[predicate])
            local function natural(v) return type(v)=="number" and v>=0 and v<=9007199254740991 and v%1==0 end
            local function clock(v) return type(v)=="number" and v>=0 and v<math.huge end
            local function bounded(v,n) return type(v)=="string" and #v>0 and #v<=n and v:match("^[%w._-]+$") end
            local function relative(v)
                if type(v)~="string" or #v==0 or #v>512 or path.is_absolute(v) or
                    not v:match("^[%w._/-]+$") then return false end
                for part in v:gmatch("[^/]+") do if part=="." or part==".." then return false end end
                return true
            end
            local crash=name=="b-crash-away"
            assert(input.mode=="Full" and not special and (crash or name=="b-clean-away") and
                role=="Host" and attempt==1 and limit==deadline and clock(deadline) and clock(failure_observed_ms))
            assert(bounded(label,128) and natural(run) and run>0)
            local signal=assert(provider.plan.Signals[name])
            assert(signal.SourceRole=="Host" and natural(signal.Tick) and selected==obs.commits[signal.Tick] and
                type(selected)=="table" and selected.tick==signal.Tick and
                signal.Kind==(crash and "ConfirmedTickAfterPeerExpiry" or "ConfirmedTick"))
            local host_record=assert(records.Host)
            assert(host_record.attempt==attempt and host_record.pid==pid and host_record.native_capture==capture)
            local candidate_role=crash and "BClean" or "B"
            local candidate_record=assert(records[candidate_role])
            assert(candidate_record.attempt==(crash and 2 or 1))
            assert(predicate~="full-crash-timeout-evidence" or crash)
            local function actor(which)
                local a=observed_actor(which);assert(type(a)=="table" and a.role==which)
                local source=assert(original_attempts[which] and original_attempts[which].source)
                assert(natural(a.attempt) and a.attempt>0 and natural(a.pid) and a.pid>0 and a.pid<=4294967295 and
                    natural(a.identity) and a.identity==captures[which] and
                    type(a.capture)=="string" and #a.capture==32 and a.capture:match("^%x+$") and
                    source.capture==a.capture and source.role==which and source.attempt==a.attempt and
                    (source.pid==nil or source.pid==a.pid))
                return {role=which,attempt=a.attempt,pid=a.pid,capture=a.capture,identity=a.identity}
            end
            local host=actor("Host");local candidate=actor(candidate_role)
            local function retained(row)
                if row==nil or row==json.purenull then return json.purenull end
                assert(type(row)=="table" and natural(row.tick) and natural(row.sequence) and
                    obs.journal[row.sequence]==row and type(row.originalRaw)=="string" and
                    row.originalRef==host_record.authority..":"..(row.sequence+1))
                local source=path.relative(host_record.authority,ctx.work_dir):gsub("\\","/")
                assert(relative(source))
                local digest=obs.digest(row.originalRaw);assert(pin(digest))
                return {tick=row.tick,sequence=row.sequence,line=row.sequence+1,source=source,
                    ref=source..":"..(row.sequence+1),retainedRawSha256=digest,
                    status="original-retained; sample-time-unavailable"}
            end
            local selected_sample=retained(selected)
            local latest=host_record.latest_tick;assert(latest==nil or natural(latest))
            local host_sample=retained(latest and obs.commits[latest])
            if host_sample~=json.purenull then assert(host_sample.tick==latest) end
            local expiry=json.purenull
            if crash then
                local registered=assert(signal.RequiresPeerExpiry)
                assert(natural(provider.plan.AnchorTick) and registered.Player=="B" and registered.Attempt==2 and
                    registered.ProcessRole=="BClean" and registered.TimeoutSeconds==10 and
                    registered.BeforeTick==provider.plan.AnchorTick+3440)
                expiry={beforeTick=registered.BeforeTick,comparison="lt",timeoutSeconds=10,minimumIdleMilliseconds=10000}
            end
            local verdict=candidate_record.stop and candidate_record.stop.verdict
            if verdict~="client-local-disconnect" and verdict~="crash-exit" then verdict=json.purenull end
            local retirement_present=json.purenull
            if predicate=="full-retirement-missing" then retirement_present=false
            elseif predicate=="full-retirement-tuple" or predicate=="full-crash-timeout-evidence" then retirement_present=true end
            local row={schemaVersion=1,phase="verify-role-barrier",barrier=name,mode="Full",predicate=predicate,
                runId=label,run=run,session=run,actor=host,host=host,candidate=candidate,
                ownerState={latestKnownHostTick=latest or json.purenull,stopPresent=candidate_record.stop~=nil,
                    stopVerdict=verdict or json.purenull,
                    admissionPresent=candidate_record.baselineEpoch~=nil and obs.admissions[candidate_record.baselineEpoch]~=nil,
                    selectedEventPresent=retirement_present,issuedEvidenceId=json.purenull},
                limits={tick=selected.tick,comparison="le",observedComparisonTick=json.purenull,
                    wallDeadlineMs=json.purenull,sessionDeadlineMs=deadline,continuityLeadTicks=json.purenull,peerExpiry=expiry},
                clock={source="xmake-os.mclock-ms",failureObservedMs=failure_observed_ms,sampleKind="failed-decision-reporter-entry"},
                hostSample=host_sample,selectedSample=selected_sample,
                hostSampleStatus=host_sample==json.purenull and "unavailable" or "last-retained; sample-time-unavailable",
                selectedSampleStatus="original-retained; sample-time-unavailable"}
            if ctx.launch_record~=record or debug.getmetatable(record)~=nil or ctx.launch_failure~=nil or
                record.providerFailure~=nil or record.failureCode~=nil or record.primaryFailure~=nil then return end
            record.providerFailure=row;record.failureCode=code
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
    local prepared,problem=pcall(function()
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
        keep_cause(ctx,problem)
        local cleaned=true
        local held=full_io or ctx.daybreak_full_custody
        if held then local ok=pcall(held.abort);cleaned=cleaned and ok end
        local ok=pcall(connection.release);cleaned=cleaned and ok
        if hostless then local proved=pcall(prove_credentials_removed);cleaned=cleaned and proved end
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
    -- Issued inside B's hold and before B exists, never after the loss.
    local function issue_replacement(first_reference)
        scan()
        local held={issuedAt=os.time(),hostTick=records.Host.latest_tick,firstEvidenceId=first_reference}
        -- A diagnostic failure must not fail the run, as for B:1.
        pcall(function()
            if ctx.launch_record then ctx.launch_record.daybreakIssueObservation={schemaVersion=1,mode=input.mode,runId=label,run=run,session=run,
                role="BClean",attempt=2,status="requested; not-acquired",host=observed_actor("Host"),sample=observed_host()} end
        end)
        held.file,held.evidenceId=connection.issue_early("B",2)
        scan();held.readTick=records.Host.latest_tick
        assert(held.readTick<provider.plan.AnchorTick,"original variant anchor expired before first issue")
        replacement.hold(held)
    end
    -- Everything the replacement loads, plus watches for an added file beside it.
    local function replacement_inputs()
        local client=path.directory(images.client)
        local list={{"tree",stage},{"tree",client},{"absent",path.join(client,"assets")},
            {"file",images.server},{"file",images.worker},{"file",manifest}}
        for _,file in ipairs(assert(staged,"replacement stage inventory missing")) do
            table.insert(list,{"file",path.join(stage,file.Path)})
        end
        local step=recipe("BClean")
        if step.Script then table.insert(list,{"file",step.Script}) end
        return list
    end
    function provider.request(role,attempt)
        budget();assert(expected_attempt(role)==attempt and not requests[role] and captures[role],"unselected or reused role attempt")
        -- A rejoin keeps one verification from the original B request, well
        -- before its +94 hold, until the replacement is acquired.
        replacement_hold(input.mode,role,nil,
            connection.holding(rejoin_hold and role=="BClean" and rejoin_hold.through or role))
        connection.begin_start(rejoin_hold and role=="B" and rejoin_hold.through or nil)
        if rejoin_hold and role=="BClean" then rejoin_hold.arm() end
        local env={};local image=role=="Host" and images.server or role=="Incompatible" and provider.incompatible or images.client
        local name=role=="Host" and "server" or "client"
        local bound=build.private_role(ctx,e,image,pins.PrivateHelperSha256)
        assert(bound.receiptSha256==(role=="Incompatible" and provider.incompatible_binding.receiptSha256 or pins.RoleBuildSha256[name]),"original role package changed")
        deadline_environment_guard(os.getenvs());deadline_environment_guard(e.envs);deadline_environment_guard(bound.envs)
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
            table.join2(argv,same_name_arguments(os.getenv("WRECKSHOP_SAME_NAME"),paired,ctx.work_dir,ctx.launch_record))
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
            if hostless then
                assert(role=="A","pending connection issues only A")
            elseif input.mode=="RejoinVariant" then
                if role=="B" then assert(records.Host.latest_tick<provider.plan.AnchorTick,"original variant anchor expired before first issue") end
            elseif role=="A" then
                assert(records.Host.latest_tick<provider.plan.AnchorTick,"original A anchor expired before issue")
            elseif not paired then
                assert(phases[provider.plan.BeforeB] and records.A and phases[provider.plan.BeforeB].process==records.A.identity,
                    "original A checkpoint must precede B issuance")
                if input.mode=="Protocol" and role=="B" then
                    assert(finished.Incompatible and phases["protocol-a-after"] and phases["protocol-host-after"] and
                        records.Host.latest_tick<provider.plan.Signals["b-first-join"].ByTick,"original protocol continuity window closed before B:2 issue")
                end
            end
            local player=role=="A" and "A" or "B"
            pcall(function()
                -- The pre-issued ticket is taken below. Nothing is requested here.
                if ctx.launch_record and not (replacement and role=="BClean") then ctx.launch_record.daybreakIssueObservation={schemaVersion=1,mode=input.mode,runId=label,run=run,session=run,
                    role=role,attempt=attempt,status="requested; not-acquired",host=observed_actor("Host"),sample=observed_host()} end
            end)
            local ticket,issued_ref
            if paired or hostless then
                -- With no Host no ticket is issued. A uses its provisioned token as it is.
                ticket=hostless and path.join(connection.directory,"client-0.token") or connection.reserve(player,attempt)
                -- The existing child selector identifies this supervised mode
                -- and original role; hostless PendingConnection keeps bare A.
                env.WRECKSHOP_PAIRED_READY=paired and ("EarlyMovement:"..role) or role
                for _,suffix in ipairs({".ready",".release",".connecting"}) do
                    local file=ordinary(trace..suffix)
                    assert(not os.exists(file),"original paired marker already exists")
                end
            elseif replacement and role=="BClean" then
                local held=replacement.take()
                ticket,issued_ref=held.file,held.evidenceId
            else
                ticket,issued_ref=connection.issue(player,attempt)
                if replacement and role=="B" then issue_replacement(issued_ref) end
            end
            issue_reference=issued_ref
            argv={image,"--join",stock.Experience,endpoint,ticket};cwd=path.join(stage,"movement")
            if step.Script then
                assert(os.isfile(step.Script) and not os.islink(step.Script) and hash.sha256(step.Script):upper()==step.ScriptSha256,"original authored script changed")
                table.insert(argv,"--script");table.insert(argv,step.Script)
            end
            env.WRECKSHOP_CLIENT_QUIT_FILE=quit
            if not steady then
                env.WRECKSHOP_PRESENTATION_TRACE="1"
                if not (input.mode=="Protocol" and role=="Incompatible") then
                    env.WRECKSHOP_FRAME_DIR=path.join(frame_root,role);assert(not os.exists(env.WRECKSHOP_FRAME_DIR));os.mkdir(env.WRECKSHOP_FRAME_DIR)
                end
            end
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
        deadline_host_environment(role,attempt,env,argv,cwd,trace,quit,bound,endpoint)
        assert(os.isdir(cwd) and not os.islink(cwd),"original staged working directory missing")
        local request={argv=argv,cwd=cwd,envs=env,quit=quit,trace=trace,issuedEvidenceId=issue_reference,ticket=role~="Host" and role~="Blank" and argv[5] or nil,
            launched=step and {Role=role,Attempt=attempt,Script=step.Script,ScriptSha256=step.ScriptSha256} or nil}
        if initial_window_selector and (role=="A" or role=="B") then
            assert(attempt==1 and not requests[role] and provider.plan and
                records.Host.latest_tick<provider.plan.AnchorTick,"original Steady initial window is late or repeated")
            assert(initial_window_selector({run=run,session=run,label=label,role=role,attempt=attempt,
                identity=captures[role]},request)==true,"original Steady initial-window scope unavailable")
            request.steadyInitialWindow={variant=role=="A" and "OriginalSteadyLeft" or "OriginalSteadyRight",
                run=run,session=run,role=role,attempt=1,identity=captures[role],width=1280,height=720}
        end
        if special then special.role_request(role,request) end
        connection.expect(role);requests[role]=request
        -- After B's own role check and issue, before its complete input check.
        -- The ticket is read once more, now that the holder keeps it.
        if rejoin_hold and role=="B" then
            rejoin_hold.hold(replacement_inputs(),replacement.held().file,function(file) connection.verify(file) end)
        end
        return request
    end
    function provider.confirm_start(role,attempt,request)
        budget();assert(requests[role]==request and expected_attempt(role)==attempt and not records[role],"original role request substituted")
        local name=role=="Host" and "server" or "client"
        local image=role=="Incompatible" and provider.incompatible or images[name]
        local expected=role=="Incompatible" and input.incompatible or pins.ArtifactSha256[name]
        -- A held program was hashed by this start and cannot have changed since.
        assert(request.argv[1]==image and (connection.held_program(image) or role_image_hash(image))==expected,
            "original role image changed")
        local bound=build.private_role(ctx,e,image,pins.PrivateHelperSha256)
        assert(bound.receiptSha256==(role=="Incompatible" and provider.incompatible_binding.receiptSha256 or pins.RoleBuildSha256[name]),"original role receipt changed")
        local held_read=rejoin_hold and role=="BClean" and rejoin_hold.ticket_read(request.ticket)
        if request.ticket and not paired and not held_read then connection.verify(request.ticket) end
        if replacement and role=="BClean" then
            scan()
            early.check_before_start(obs.journal,obs.admissions,records.B.baselineEpoch,obs.decimal)
            early.check_life(replacement.held().issuedAt,os.time())
        end
        if request.launched and request.launched.Script then
            assert(hash.sha256(request.launched.Script):upper()==request.launched.ScriptSha256,"original script changed before admission")
        end
        if special and special.confirm_start then assert(special.confirm_start(role,request)==true,"selected original admission changed") end
        if rejoin_hold and role=="BClean" then rejoin_hold.disarm() end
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
    -- Steady's Host PF1 capture is distinct from its authority journal.
    -- Retain it only after the original native closure; never derive its pin at publication.
    local function steady_host_trace(r,retain)
        if input.mode~="Steady" or r.role~="Host" then return end
        assert(finished.Host and r.stop_mode=="Clean","original Steady Host capture is not cleanly closed")
        local expected=path.join(ctx.work_dir,"Host.trace.jsonl")
        assert(requests.Host.trace==expected and r.capture==expected and os.isfile(ordinary(expected)),
            "original Steady Host capture path differs")
        local digest=hash.sha256(expected):upper()
        assert(pin(digest),"original Steady Host capture digest missing")
        if retain then
            assert(r.traceSha256==nil,"original Steady Host capture digest already retained")
            r.traceSha256=digest
        else
            assert(pin(r.traceSha256) and digest==r.traceSha256,"original Steady Host capture changed after closure")
        end
    end
    function provider.started(role,attempt,pid,directory)
        assert(requests[role] and not records[role] and directory==path.join(ctx.work_dir,role),"original acquisition substituted")
        local running=core.read(path.join(directory,"running.json"))
        assert(running.schema==1 and running.pid==pid and type(pid)=="number" and pid>0,"original native acquisition missing")
        local r={role=role,attempt=attempt,pid=pid,identity=captures[role],run=run,session=run,directory=directory,
            stdout=path.join(directory,"stdout.log"),stderr=path.join(directory,"stderr.log"),capture=requests[role].trace,
            authority=requests[role].trace..".authority.jsonl",workerLog=requests[role].envs.WRECKSHOP_WORKER_LOG,issuedEvidenceId=requests[role].issuedEvidenceId,image=requests[role].argv[1],frames=requests[role].envs.WRECKSHOP_FRAME_DIR,native_capture=running.capture}
        assert(connection.register(r));records[role]=r
        original_launch_attempt(role,attempt,pid,directory,r.native_capture,false);budget()
        -- The engine and source comparison, while B starts and before its hold
        -- tick, so the replacement window does not repeat it.
        if rejoin_hold and role=="B" then
            local compare_started=os.mclock()
            rejoin_hold.compare(function() build.private_role(ctx,e,images.client,pins.PrivateHelperSha256) end)
            local duration=os.mclock()-compare_started
            scan();budget()
            -- The margin before the hold tick, for the live run's record only.
            pcall(function()
                if ctx.launch_record then ctx.launch_record.replacementComparison=
                    {schemaVersion=1,durationMs=duration,host=observed_host()} end
            end)
        end
        return true
    end
    function provider.paired_ready()
        assert(paired and not paired_owner,"unselected or repeated paired readiness")
        paired_owner=import("paired_ready",{rootdir=os.scriptdir(),anonymous=true}).open(
            ctx,e,records,requests,run,captures,budget,provider.ops)
        assert(paired_owner.ready()==true,"paired original readiness missing")
        assert(paired_owner.prepare("A")==true and paired_owner.prepare("B")==true,"paired original preparation failed")
        return true
    end
    function provider.connect_ready(role)
        assert(paired and paired_owner and (role=="A" or role=="B"),"unselected paired connection")
        -- Retain every entered boundary, including the one that throws. These
        -- memory-only timings observe existing work; they do not scan, hash,
        -- issue, publish or supply a timestamp for a cached Host observation.
        local history
        if type(ctx.launch_record)=="table" then
            if ctx.launch_record.daybreakPairedReleaseHistory==nil then
                ctx.launch_record.daybreakPairedReleaseHistory=core.array({})
            end
            if type(ctx.launch_record.daybreakPairedReleaseHistory)=="table" then
                history=ctx.launch_record.daybreakPairedReleaseHistory
            end
        end
        local call
        local function timing_entered(kind,stage)
            if not history then return end
            local row={schemaVersion=1,ordinal=#history+1,callOrdinal=call and call.ordinal or nil,
                kind=kind,stage=stage,status="entered",clock="xmake-os.mclock-ms",enteredMs=os.mclock(),
                mode=input.mode,runId=label,run=run,session=run,role=role,attempt=1}
            table.insert(history,row)
            return row
        end
        local function timing_returned(row)
            if not row then return end
            row.returnedMs=os.mclock()
            row.elapsedMs=row.returnedMs-row.enteredMs
            row.status="returned"
        end
        call=timing_entered("callback","connect-ready")
        if call then call.callOrdinal=call.ordinal end
        local initial=timing_entered("operation","initial-readiness-check")
        budget();provider.ops.check();scan()
        timing_returned(initial)
        local record=assert(records[role]);local request=assert(requests[role])
        -- The provider owns one fresh input holder through these unchanged
        -- original checks and publication, including failure/close handling.
        local function original_sequence()
        local original=timing_entered("operation","original-attempt-and-window")
        original_launch_attempt(role,1,record.pid,record.directory,record.native_capture,false)
        if role=="A" then
            assert(records.Host.latest_tick<provider.plan.AnchorTick,"original A anchor expired before issue")
        else
            local observed=assert(phases["a-exit"],"original A exit required before B issue")
            assert(observed.process==records.A.identity and
                observed.tick==provider.plan.Signals["a-exit"].Tick and
                provider.plan.Signals["b-first-join"].ByTick-observed.tick==600,
                "original paired A exit or B window changed")
        end
        timing_returned(original)
        local function release_boundary(stage)
            local boundary=timing_entered("boundary",stage)
            budget();provider.ops.check();scan()
            local cutoff=role=="A" and provider.plan.AnchorTick or provider.plan.Signals["b-first-join"].ByTick
            if boundary then
                boundary.hostTick=records.Host.latest_tick;boundary.cutoff=cutoff
                boundary.hostObservation="cached-original-after-existing-scan; sample-time-unavailable"
            end
            if ctx.launch_record then
                ctx.launch_record.daybreakConnectRelease={schemaVersion=1,role=role,stage=stage,
                    observedMs=os.mclock(),hostTick=records.Host.latest_tick,cutoff=cutoff,status="entered"}
            end
            if records.Host.latest_tick>=cutoff then
                cutoff_observed("paired-connect-"..role,role,cutoff,"exclusive release window reached")
            end
            assert(records.Host.latest_tick<cutoff,"paired original release window expired")
            timing_returned(boundary)
        end
        paired_owner.before_issue(role)
        release_boundary("current-input-verification")
        local verification=timing_entered("operation","current-input-verification")
        local verified=input.verify(true)
        assert(verified.sha256==pins.PrivateHelperSha256 and verified.client==pins.RoleBuildSha256.client and
            verified.server==pins.RoleBuildSha256.server,"paired original release package changed")
        local bound={receiptSha256=verified.client}
        -- This same-boundary verifier freshly hashed the actual client against
        -- receipt.program. Bind that observation to the independent image pin
        -- through the exact verified receipt, without hashing the client twice.
        local receipt_file=ordinary(images.client..".build.json")
        assert(os.isfile(receipt_file),"paired original client receipt missing")
        local receipt_raw=io.readfile(receipt_file,{encoding="binary"})
        assert(type(receipt_raw)=="string" and e.files.digest(receipt_raw)==bound.receiptSha256,
            "paired original client receipt changed after verification")
        local receipt=core.decode(receipt_raw,"paired original client receipt")
        assert(receipt.program==pins.ArtifactSha256.client,"paired original client image changed")
        timing_returned(verification)
        if ctx.launch_record then
            ctx.launch_record.daybreakIssueObservation={schemaVersion=1,mode=input.mode,runId=label,run=run,session=run,
                role=role,attempt=1,status="ready; not-connected",host=observed_actor("Host"),sample=observed_host()}
        end
        release_boundary("fresh-issuance")
        local issuance=timing_entered("operation","fresh-issuance")
        local ticket,reference=connection.issue(role,1)
        assert(ticket==request.ticket,"paired reserved connection file changed")
        timing_returned(issuance)
        release_boundary("fresh-ticket-verification")
        local ticket_verification=timing_entered("operation","fresh-ticket-verification")
        connection.verify(ticket)
        if request.launched.Script then
            assert(hash.sha256(request.launched.Script):upper()==request.launched.ScriptSha256,
                "paired original script changed")
        end
        timing_returned(ticket_verification)
        request.issuedEvidenceId=reference;record.issuedEvidenceId=reference
        release_boundary("marker-publication")
        -- This existing call includes marker publication and its original
        -- connecting acknowledgement wait; this duration does not split them.
        local publication=timing_entered("operation","marker-publication")
        local released=paired_owner.release(role)
        timing_returned(publication)
        if ctx.launch_record then
            ctx.launch_record.daybreakConnectRelease.status="returned"
            ctx.launch_record.daybreakConnectRelease.returnedMs=os.mclock()
        end
        return released
        end
        local released=connection.with_paired_connection(role,original_sequence)
        timing_returned(call)
        return released
    end
    local function wait_signal(name,signal,ops)
        local r=assert(records[signal.SourceRole],"original signal role absent")
        -- A confirmed tick can lie far past the anchor, as the H11 recovery tail does.
        local target=signal.Tick or provider.plan.AnchorTick
        local until_time=math.min(deadline,os.mclock()+30000+math.max(0,(target-(records.Host.latest_tick or 0))*1000/60))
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
            local within_continuity=after<provider.plan.Signals["b-first-join"].ByTick
            if not within_continuity then
                protocol_failure("protocol-continuity-exhausted",name,role,attempt,pid,capture,limit,
                    provider.plan.Signals["b-first-join"].ByTick,nil,refusal,after)
            end
            assert(within_continuity,"protocol refusal left no original A continuity window")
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
                sample=protocol.refusal(obs,candidate,assert(phases["a-exit"]),pins.ProtocolSha256,input.diagnosticProjectSha256,signal.ByTick)
                if not sample then
                    local before_cutoff=records.Host.latest_tick<signal.ByTick
                    if not before_cutoff then
                        protocol_failure("protocol-cutoff-without-event",name,role,attempt,pid,capture,limit,signal.ByTick,until_time,nil,records.Host.latest_tick)
                    end
                    assert(before_cutoff,"protocol refusal missed original B cutoff")
                end
                local wait_observed_ms=os.mclock()
                local within_wait=wait_observed_ms<until_time
                if not within_wait then
                    protocol_failure("protocol-wait-expired",name,role,attempt,pid,capture,limit,signal.ByTick,until_time,sample,nil,wait_observed_ms)
                end
                assert(within_wait,"original protocol refusal wait expired")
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
            full_module.retirement(name,provider.plan,records,sample,obs,function(predicate)
                full_retirement_failure(predicate,name,role,attempt,pid,capture,limit,sample)
            end)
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
        local stop_step=provider.current_step
        local stop_cutoff=stop_step and stop_step.BeforeTick
        local stop_history
        -- Memory-only diagnostics never replace the original stop outcome.
        local function stop_note(field,tick)
            if not stop_cutoff then return end
            pcall(function()
                if not stop_history then
                    if field~="enteredMs" or type(ctx.launch_record)~="table" then return end
                    local rows=ctx.launch_record.daybreakCleanStopPublicationHistory
                    if rows==nil then rows=core.array({});ctx.launch_record.daybreakCleanStopPublicationHistory=rows end
                    if type(rows)~="table" then return end
                    stop_history={schemaVersion=1,scope="clean-stop-publication",clock="xmake-os.mclock-ms",
                        ordinal=#rows+1,role=role,attempt=r.attempt,cutoff=stop_cutoff,status="entered"}
                    table.insert(rows,stop_history)
                end
                stop_history[field]=os.mclock()
                if field=="freshSampleObservedMs" then
                    stop_history.hostTick=tick
                    stop_history.hostSampleTime="unavailable"
                elseif field=="quitWriteReturnedMs" then stop_history.status="published" end
            end)
        end
        stop_note("enteredMs")
        if role=="Incompatible" then
            assert(phases["protocol-refusal"],"incompatible clean stop requires actual native refusal")
        elseif role~="Host" then
            local pending=pending_quit(provider.plan,provider.current_step,role)
            if pending then
                -- A client that already joined proves nothing about a pending quit.
                assert(not r.baselineEpoch,"planned pre-baseline quit arrived after the first baseline")
            elseif steady then
                assert(r.baselineEpoch,"original first baseline required before clean leave")
                steady.check_window(provider.plan.AnchorTick,records.Host.latest_tick)
            else
                assert(role=="Blank" or r.baselineEpoch,"original first baseline required before clean leave")
                -- No joined framebuffer exists before a first baseline.
                stop_note("visualEnteredMs")
                local until_time=math.min(deadline,os.mclock()+5000)
                while os.mclock()<until_time do
                    budget();r.visual=visual.observe(r,obs.fields,core)
                    if r.visual then break end
                    os.sleep(100)
                end
                assert(r.visual,"original joined framebuffer evidence missing before stop")
                stop_note("visualReturnedMs")
            end
        end
        if stop_cutoff then
            budget();provider.ops.check();scan()
            stop_note("freshSampleObservedMs",records.Host and records.Host.latest_tick)
            budget()
        end
        -- Read before the quit is written, so the Host's replacement record came first.
        local phase=phases["overlap-retired-old-generation"]
        if role=="B" and phase and obs.decimal(phase.retired.epoch)==r.baselineEpoch then
            r.replaced={variant=input.variant,epoch=tonumber(r.baselineEpoch)}
        end
        stop_note("prewriteGuardEnteredMs")
        if stop_cutoff then
            local tick=records.Host and records.Host.latest_tick
            if tick and tick>=stop_cutoff then
                cutoff_observed(stop_step.Control or stop_step.Signal or stop_step.Action,role,
                    stop_cutoff,"exclusive BeforeTick reached")
            end
            assert(tick and tick<stop_cutoff,(input.mode=="RejoinVariant" or input.mode=="Protocol") and
                "original stop cutoff elapsed" or "original Full operation cutoff elapsed")
        end
        connection.write(q.quit,"");r.stop_requested=true;r.stop_mode="Clean"
        stop_note("quitWriteReturnedMs")
        local until_time=math.min(deadline,os.mclock()+10000)
        while not os.isfile(path.join(r.directory,"exit.json")) do budget();assert(os.mclock()<until_time,"original clean stop deadline exceeded");os.sleep(10) end
        r.exit_seen_ms=os.mclock()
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
        return output,errors,epoch,r.replaced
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
        if rejoin_hold and role=="BClean" then rejoin_hold.stopped(connection.release_role_hold) end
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
        steady_host_trace(r,true)
        return true
    end
    -- One client, no Host: publish the paired release, then quit while it connects.
    local function quit_while_connecting(ops)
        ops.start("A",1)
        local r,q=assert(records.A),requests.A
        local expected=string.format("v1 %.0f %.0f A 1 %.0f %.0f",run,run,captures.A,r.pid)
        local function await(suffix)
            local file=ordinary(q.trace..suffix)
            while not os.exists(file) do budget();ops.check();os.sleep(25) end
            assert(os.isfile(file) and not os.islink(file) and io.readfile(file,{encoding="binary"})==expected,
                "original pending connection marker differs")
        end
        await(".ready")
        local release=ordinary(q.trace..".release")
        local pending=release..".pending"
        assert(not os.exists(release) and not os.exists(pending) and not os.exists(q.trace..".connecting"),
            "preserving prior paired publication")
        io.writefile(pending,expected,{encoding="binary"})
        local released_ms=os.mclock()
        e.files.publish(pending,release,hash.sha256(pending):upper())
        await(".connecting")
        local connecting_ms=os.mclock()
        provider.current_step=provider.plan.Steps[2]
        ops.stop("A","Clean")
        local times={scope=provider.scope,pid=r.pid,provisionedMs=provisioned_ms,releasedMs=released_ms,
            connectingMs=connecting_ms,exitedMs=r.exit_seen_ms,stopReturnedMs=os.mclock()}
        -- Recorded before the limits, so a miss keeps its times.
        if ctx.launch_record then ctx.launch_record.pendingConnection=times end
        -- The client's connection timeout is 10 s and a token lives 60 s. The
        -- release precedes the connection and provisioning precedes the token.
        pending_exit_check(times)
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
        if hostless then
            provider.plan=import("tools.pipeline.domains.daybreak.plan",opt).pending(ctx,input,stock)
            return quit_while_connecting(ops)
        end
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
            source+(steady and steady.anchor_lead() or
                math.max(input.mode=="RejoinVariant" and 1500 or 2700,stock.MinimumAnchorLeadTicks))
        local planner=import("tools.pipeline.domains.daybreak.plan",opt)
        provider.plan=(steady and planner.steady or planner.make)(ctx,input,stock,anchor,source)
        if deadline_capture then
            input.verify()
            local selected=deadline_capture.selection
            local first,last=provider.plan.AnchorTick+61,provider.plan.AnchorTick+63
            deadline_coverage=selected.FirstTick<=first and last<=selected.LastTick
            if ctx.launch_record then
                ctx.launch_record.protocolDeadlineCoverage={schemaVersion=1,
                    status=deadline_coverage and "fixed-window-contains-materialized-anchor" or "unavailable",
                    firstRequiredTick=first,lastRequiredTick=last,
                    firstSelectedTick=selected.FirstTick,lastSelectedTick=selected.LastTick}
            end
            assert(deadline_coverage,"fixed deadline capture does not cover the materialized anchor")
        end
        if full_owner then
            full_owner.bind(provider.plan)
            provider.fullReviewPlan=full_public.handoff(ctx,input,flags,provider.d29StartupBinding,path.join(ctx.work_dir,"materialized-plan.json"))
        end
        if paired then
            ops.start("A",1);ops.start("B",1)
            assert(ops.paired_ready()==true,"original paired windows not ready")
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
        local control_window
        for step_number,step in ipairs(provider.plan.Steps) do
            budget();scan();provider.current_step=step
            if step.BeforeTick then if records.Host.latest_tick and records.Host.latest_tick>=step.BeforeTick then cutoff_observed(step.Control or step.Signal or step.Action,step.Role,step.BeforeTick,"exclusive BeforeTick reached") end;assert(records.Host.latest_tick<step.BeforeTick,"original Full operation cutoff elapsed") end
            if step.Action=="Start" then if step.Role~="Host" then
                if paired then assert(ops.connect_ready(step.Role)==true,"original paired release refused")
                else ops.start(step.Role,step.Attempt or 1) end
            end
            elseif step.Action=="Wait" then
                local signal=assert(provider.plan.Signals[step.Signal])
                if step.Signal=="host-ready" and phases["host-ready"] then signal=provider.plan.Signals[step.Signal] end
                if input.mode=="Full" and (step.Signal=="a-exit" or step.Signal=="b-first-join" or step.Signal=="fresh-worker-control" or
                    step.Signal=="b-clean-away" or step.Signal=="b-clean-rejoin" or step.Signal=="b-holds-before-crash" or step.Signal=="b-crash-away" or step.Signal=="b-crash-rejoin") then
                    ops.barrier(step.Role,step.Signal)
                else wait_signal(step.Signal,signal,ops) end
                if input.mode=="Full" and step.Signal=="b-first-join" and input.d29.Case=="FullDisplay" then
                    -- Client stdout may precede the complete original Host line.
                    local publication=import("tools.pipeline.domains.gameplay.session.full_publication",opt)
                    local until_time=math.min(deadline,os.mclock()+30000)
                    local baseline=assert(phases["b-first-join"])
                    while true do
                        budget();ops.check();scan()
                        if publication.ready(obs,records,baseline,provider.plan,os.mclock(),until_time) then break end
                        os.sleep(25)
                    end
                    assert(full_owner.submit())
                end
                -- A complete check per operation outlasts a control's window.
                -- Set up here, long before the first one; no role starts until
                -- after B's clean leave.
                if input.mode=="Full" and step.Signal=="b-first-join" then
                    -- The block ends at B's clean stop, the first after the last control.
                    local ends
                    for _,later in ipairs(provider.plan.Steps) do
                        if later.Action=="Stop" and later.Role=="B" then ends=later.BeforeTick;break end
                    end
                    control_window={openedMs=os.mclock(),openTick=records.Host.latest_tick,controls={},
                        knownLimit="a change through an earlier writable mapping is seen only by the closing check, and never if reverted first"}
                    if ctx.launch_record then ctx.launch_record.daybreakControlHold=control_window end
                    connection.open_control_window((assert(ends,"control block has no planned end")-records.Host.latest_tick)*1000/60,control_window)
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
                if control_window then
                    table.insert(control_window.controls,{control=step.Control,returnedMs=os.mclock(),
                        appliedTick=receipt and receipt.Tick,beforeTick=step.BeforeTick})
                end
                if original_control then original_control.phase="caller-boundary-returned" end
                assert(receipt and receipt.Control==step.Control,"original control reply missing");table.insert(control_receipts,receipt)
            elseif step.Action=="Hold" then
                assert(steady,"unselected original hold")
                local until_time=math.min(deadline,
                    os.mclock()+30000+math.max(0,(step.UntilTick-records.Host.latest_tick)*1000/60))
                while records.Host.latest_tick<step.UntilTick do
                    budget();ops.check();scan()
                    assert(os.mclock()<until_time,"original steady window did not finish")
                    os.sleep(100)
                end
            elseif step.Action=="Stop" then
                ops.stop(step.Role,step.Mode)
                -- B's quit file is a private write with the same short window.
                if control_window and step.Role=="B" then
                    assert(#control_receipts==#provider.plan.ProtectedControls,"control block ended before its last control")
                    control_window.closeTick=records.Host.latest_tick
                    connection.close_control_window(control_window)
                    control_window=nil
                end
            else raise("unregistered original plan operation") end
        end
        return true
    end
    function provider.credentials_removed() return credentials_removed end
    local function complete_hostless()
        assert(not verified and executed and provider.plan and finished.A and not requests.Host and not records.Host,
            "original pending connection roles incomplete")
        local row=assert(connection.closed_roles("A").A)
        assert(row.cancelled==false and row.timed_out==false,"original role failed or was substituted")
        assert(records.A.capture_end,"original client capture footer missing")
        for _,line in ipairs(obs.client_rows(records.A,true) or {}) do
            assert(not line.baseline,"pending connection client received a baseline")
        end
        input.verify()
        verified=true
        assert(provider.drain_workers()==true and provider.release()==true,"pending connection cleanup incomplete")
        return true
    end
    function provider.complete()
        if hostless then return complete_hostless() end
        assert(not verified and executed and provider.plan and finished.Host and (input.mode=="RejoinVariant" and finished.B and finished.BClean or finished.A and (input.mode=="H11" or finished.B)),"original selected roles incomplete")
        assert(input.mode=="RejoinVariant" or not replacement and not provider.plan.PreIssuedReplacement,
            "pre-issued replacement ticket outside RejoinVariant")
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
            assert(provider.plan.PreIssuedReplacement==true,"pre-issued replacement ticket binding differs")
            local issued=early.verify(obs.journal,obs.admissions,records.B.baselineEpoch,records.BClean.baselineEpoch,
                replacement.held(),records.BClean.issuedEvidenceId,obs.decimal)
            if ctx.launch_record then ctx.launch_record.preIssuedTicket=issued end
            if input.variant=="crash-rejoin-moving-owner" then
                local native=assert(phases["replacement-retired-old-peer-before-timeout"])
                provider.outcomes=import("tools.pipeline.domains.daybreak.moving_rejoin",opt).verify(
                    provider.plan,records,phases,obs,native)
            else
                provider.outcomes=rejoin.verify(provider.plan,records,phases,obs)
            end
            provider.rejoinObservations=rejoin.native_sources(provider.plan,records,phases,obs)
            provider.rejoinObservations.FrameReference=rejoin.frame_reference(records,phases,obs)
            if input.variant=="crash-rejoin-inside-timeout" then
                local times=import("tools.pipeline.domains.launch.client_control",opt)
                -- Supplement only: nil leaves the independent public cutoff witness unresolved.
                provider.rejoinObservations.HostPostStop=rejoin.post_stop_host(provider.plan,records,obs,times.earlier)
            end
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
        if steady then
            local ids={}
            for _,role in ipairs({"A","B"}) do
                local epoch=assert(records[role].baselineEpoch,"original steady baseline missing")
                local admitted=assert(obs.admissions[epoch],"original steady admission missing")
                ids[role]={player=obs.decimal(admitted.player),epoch=epoch}
            end
            provider.outcomes=steady.verify(obs.journal,obs.commits,records.Host.authority_end,
                provider.plan.AnchorTick,ids,json.purenull,obs.decimal,function(miss)
                    if ctx.launch_record then ctx.launch_record.steadyHostMiss=miss end
                end)
            for _,role in ipairs({"A","B"}) do
                -- The observation reader has consumed this closed stream.
                local raw=io.readfile(records[role].stdout,{encoding="binary"})
                steady.check_stdout(role,function(consume)
                    for line in raw:gmatch("([^\n]*)\n") do consume((line:gsub("\r$",""))) end
                end)
            end
        end
        if special then assert(special.complete(rows)==true,"original selected completion unavailable") elseif input.mode~="RejoinVariant" and input.mode~="Protocol" and input.mode~="Full" then
            local common=worker_completion.check_completion({mode=input.mode,interrupted=false,sessionCancelled=ctx.cancelled(),executed=executed,verified=verified,
                plan=provider.plan,records=records,finished=finished,closedRoles=rows,workerOccurrences=worker_occurrences,workerEvidence=provider.workerEvidence})
            assert(common.ok,"original common completion projection refused")
        end
        input.verify()
        assert(connection.reverify()==true,"original provisioning inputs changed before collection")
        -- Recorded only after both closing checks returned.
        if rejoin_hold then
            local moved=rejoin_hold.close()
            if ctx.launch_record then ctx.launch_record.replacementWindow=moved end
        end
        for role,r in pairs(records) do
            local original=original_launch_attempt(role,r.attempt,r.pid,r.directory,r.native_capture,true)
            assert(type(r.frameControlRequested)=="boolean" and r.frameControlRequested==original.frameControlRequested,"original collection frame-control selection differs")
            assert(hash.sha256(r.stdout):upper()==r.stdoutSha256 and hash.sha256(r.stderr):upper()==r.stderrSha256 and
                hash.sha256(r.source_file):upper()==r.sourceSha256 and
                hash.sha256(path.join(r.directory,"terminal.json")):upper()==r.terminalSha256,"original closed source changed before final collection")
            steady_host_trace(r,false)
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
            steady_host_trace(r,false)
            table.insert(processes,{role=role,attempt=r.attempt,identity=r.identity,pid=r.pid,birthId=r.birthId,
                nativeCapture=r.native_capture,frameControlRequested=r.frameControlRequested,stop=r.stop_mode,stopDiagnostics=r.stop,
                exit=terminal.code,stdout=r.stdout,stderr=r.stderr,trace=r.capture,
                authority=role=="Host" and r.authority or nil,terminalSha256=r.terminalSha256,
                stdoutSha256=r.stdoutSha256,stderrSha256=r.stderrSha256,sourceSha256=r.sourceSha256,traceSha256=r.traceSha256,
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
        local rows=connection.closed_roles(nil,not verified and "failed-teardown" or nil)
        if not records.Host then workers_drained=true;return true end
        local host=assert(rows.Host)
        local qualified={}
        if verified and input.mode=="Full" then
            for key,start in pairs(worker_starts) do
                local stop=worker_stops[key]
                if not (stop and stop.sequence>start.sequence and stop.clean==true) and
                    full_module.interrupted(start,stop,obs)==true then qualified[key]=true end
            end
        end
        local checked=worker_completion.check_release({collectionVerified=verified,
            hostPresent=true,hostAccounting=host,mode=input.mode,
            workerStarts=worker_starts,workerStops=worker_stops,qualifiedInterruptions=qualified})
        if ctx.launch_record then
            ctx.launch_record.workerDrainDisposition={schemaVersion=1,status=checked.ok and "checked" or "refused",
                collectionVerified=verified,disposalOnly=checked.disposalOnly,
                semanticClosureVerified=checked.semanticClosureVerified,errors=checked.errors}
        end
        assert(checked.ok,"original Host-owned worker tree did not drain")
        workers_drained=true;return true
    end
    function provider.release()
        -- The Hostless run released at completion. Teardown only proves it again.
        if released then return prove_credentials_removed() end
        -- Diagnostic only: name a missed script row so a failed run can be explained.
        if steady and ctx.launch_record then
            for _,role in ipairs({"A","B"}) do
                pcall(function()
                    local miss=steady.script_miss(role,provider.plan.AnchorTick,
                        io.readfile(records[role].stderr,{encoding="binary"}))
                    if miss then ctx.launch_record["steadyScriptMiss"..role]=miss end
                end)
            end
        end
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
        attempt("original private connection cleanup unresolved",function()
            return connection.release(not verified and "failed-teardown" or nil)
        end)
        if hostless then attempt("pending connection credentials remain",prove_credentials_removed) end
        ctx.daybreak_release_result={complete=#failures==0,failures=failures}
        assert(#failures==0,table.concat(failures,"; "))
        if special and special.released then assert(special.released()==true,"selected source release incomplete") end
        released=hostless
        return true
    end
    return provider
end
local function preparation_call(ctx,input,flags,deadline,data,selected)
    preparation_stage(ctx,"entry")
    local ok,result=pcall(function()
        local special
        if selected then
            preparation_stage(ctx,"selected-startup")
            if selected=="trial" then
                special=import("tools.pipeline.domains.daybreak.trial_startup",{rootdir=ctx.root,anonymous=true}).prepare_trial(ctx,input,flags,deadline,data)
            else
                special=import("tools.pipeline.domains.daybreak.contact_startup",{rootdir=ctx.root,anonymous=true}).prepare_contact(ctx,input,flags,deadline,data)
            end
        end
        return prepare_owned(ctx,input,flags,deadline,data,special)
    end)
    if ok then preparation_stage(ctx,"provider-ready") else keep_cause(ctx,result) end
    if ctx.launch_record then
        local row=ctx.launch_record.daybreakPreparation
        if row then row.status=ok and "returned" or "failed" end
    end
    assert(ok,"approved Daybreak preparation failed")
    return result
end
function prepare(ctx,input,flags,deadline)
    return preparation_call(ctx,input,flags,deadline)
end
-- Internal launcher choice for the specifically approved PairPermitF run only.
-- The ordinary prepare entry never selects presentation from environment or argv.
function prepare_steady_initial_windows(ctx,input,flags,deadline)
    assert(input.mode=="Steady" and ctx.host=="windows" and not ctx.slot and
        ctx.select_steady_initial_windows==nil and ctx.open_selected_steady_pair==nil,
        "original selected Steady initial-window entry differs")
    local next_role,first,seen="A",nil,{}
    local function select_original(original,request)
        assert(type(original)=="table" and original.role==next_role and original.attempt==1 and
            type(original.run)=="number" and original.run>0 and original.run%1==0 and
            original.session==original.run and type(original.identity)=="number" and
            original.identity>0 and original.identity%1==0 and type(original.label)=="string" and
            type(request)=="table" and request.launched and request.launched.Role==original.role and
            request.launched.Attempt==1 and request.argv[2]=="--join" and not seen[request],
            "original selected Steady creation request differs")
        if first then
            assert(original.run==first.run and original.session==first.session and original.label==first.label and
                original.identity~=first.identity,"original selected Steady pair identity differs")
        else
            first={run=original.run,session=original.session,label=original.label,identity=original.identity}
        end
        seen[request]=true
        next_role=next_role=="A" and "B" or nil
        return true
    end
    ctx.select_steady_initial_windows=select_original
    local ok,result=pcall(preparation_call,ctx,input,flags,deadline)
    if not ok then ctx.select_steady_initial_windows=nil;raise("%s",result) end
    return result
end
function prepare_trial(ctx,input,flags,deadline,data)
    return preparation_call(ctx,input,flags,deadline,data,"trial")
end
function prepare_contact(ctx,input,flags,deadline,data)
    return preparation_call(ctx,input,flags,deadline,data,"contact")
end
