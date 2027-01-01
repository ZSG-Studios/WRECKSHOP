-- A public session owns process lifetime. Admission, connection issuance, protected
-- control and independent observations belong to their reviewed providers.
local pcall = import("lib.lua.pcall", {anonymous=true})

-- The supervisor decodes wide QPC values with its own codec before the
-- collection writer exists. Keep those exact tokens in a failed prefix.
function prefix_writer(root, core)
    local opts = {rootdir=root,anonymous=true}
    local identity = import("tools.pipeline.domains.gameplay.session.identity",opts)
    local null = import("core.base.json",{anonymous=true}).purenull
    return function(file, record)
        local lossless
        for _, attempt in ipairs(record.processes) do
            if identity.wide(attempt.exitObservedQpc) or identity.wide(attempt.exitQpcHz) then
                lossless = identity.codec(path.join(root,"tools/pipeline/domains/gameplay"),core)
                break
            end
        end
        if not lossless then return core.write(file,record) end
        local function copy(value)
            if type(value) == "number" and value % 1 ~= 0 then
                return lossless.decode(string.format("%.17g",value),"launch prefix number")
            end
            if value == null or type(value) ~= "table" then return value end
            if identity.wide(value) then
                return lossless.decode(identity.decimal(value),"launch prefix integer")
            end
            local result = core.is_array(value) and core.array() or {}
            for key,item in pairs(value) do result[key] = copy(item) end
            return result
        end
        return lossless.write(file,copy(record))
    end
end

local function refuse(ctx, reason)
    ctx.launch_failure = reason
    raise("%s",reason)
end

local reason_codes = import("reason",{rootdir=os.scriptdir(),anonymous=true})

local function pin(value)
    return type(value) == "string" and #value == 64 and value:match("^[0-9A-F]+$") ~= nil
end

local function check_mode(ctx, flags, mode)
    local label, timeout = flags.label, flags["timeout-seconds"] or "300"
    assert(timeout:match("^%d+$") and tonumber(timeout) >= 10 and tonumber(timeout) <= 3600,
           "Expected a whole session timeout from 10 to 3600 seconds")
    assert(not label or (#label <= 40 and label:match("^[a-z0-9][a-z0-9%-]*$") and
           not label:find("--",1,true) and label:sub(-1) ~= "-"), "Invalid live session label")
    for _,key in ipairs({"ordinary-full-fixture-sha256","contact-denial-fixture-sha256","variant-registry-sha256"}) do
        assert(not flags[key] or pin(flags[key]), "Expected uppercase reviewed fixture identity")
    end
    local local_mode = os.getenv("WRECKSHOP_LOCAL_QUALIFICATION")
    local frame, timing = os.getenv("WRECKSHOP_FRAME_CONTROL"), os.getenv("WRECKSHOP_LIVE_UPDATE_TIMING")
    if mode == "ContactDenial" then
        assert(pin(flags["contact-denial-fixture-sha256"]) and not flags["ordinary-full-fixture-sha256"] and
               not flags.variant and not frame and not timing and not local_mode,
               "Expected only the separate reviewed ContactDenial selection")
    end
    if mode == "H11" then assert(timing == "1" and not frame,"H11 requires its separate explicit update timing and no frame control") end
    if mode == "LaneLimit" then assert(not local_mode and not frame and not timing,"Unexpected LaneLimit opt-in") end
    if mode == "OfflineLocal" then assert(not local_mode,"Unexpected local qualification opt-in") end
    if mode == "PendingConnection" then
        assert(not local_mode and not frame and not timing and not flags.variant and
               not flags["ordinary-full-fixture-sha256"] and not flags["contact-denial-fixture-sha256"],
               "Unexpected PendingConnection opt-in")
    end
    if mode == "Steady" then
        assert(not local_mode and not frame and not timing and not flags.variant and
               not flags["ordinary-full-fixture-sha256"] and not flags["contact-denial-fixture-sha256"],
               "Unexpected Steady opt-in")
    end
    if mode == "GameplayZero" or mode == "GameplayImpaired" then
        assert(not local_mode and not frame and not timing and not flags.variant and
               not flags["ordinary-full-fixture-sha256"] and not flags["contact-denial-fixture-sha256"],
               "Unexpected ordinary opt-in for selected gameplay")
    end
    return tonumber(timeout)*1000, frame == "1"
end

local function reviewed(ctx,flags,subject,mode,opts,compact)
    local data = import("tools.pipeline.core.data",opts)
    local function ordinary(name)
        local file = path.absolute(name,ctx.root)
        assert(os.isfile(file) and not os.islink(file) and os.filesize(file)>0, "Missing reviewed session input")
        return file
    end
    local plan = path.join(ctx.root,"tools/pipeline/domains/gameplay/plan")
    local scenario, file = ordinary(subject), ordinary(flags["pins-file"])
    assert(scenario:match("%.json$") and file:match("%.json$"), "Session inputs must be reviewed JSON")
    local digest = hash.sha256(file)
    local raw = io.readfile(file,{encoding="binary"})
    local pins = data.decode(raw,"reviewed pins")
    assert(hash.sha256(file) == digest,"Session pins changed")
    assert(pins.CompactRolePublicationSha256 == compact,"Session pins differ from explicit compact publication")
    if compact then
        assert(path.filename(file) == "live.pins.json" and
               path.directory(path.directory(file)) == path.join(ctx.root,".data/testing/experiences/movement/multiplayer"),
               "Expected compact stage-adjacent pins")
    end
    local trial = mode == "GameplayZero" or mode == "GameplayImpaired"
    if trial or mode == "LaneLimit" or mode == "OfflineLocal" or mode == "H11" or mode == "Full" or mode == "ContactDenial" or
       mode == "PendingConnection" or mode == "Steady" then
        assert(scenario == path.join(plan,"stock.json"), "Expected the reviewed stock scenario")
    end
    if trial then
        local label = mode == "GameplayZero" and "gameplay-zero" or "gameplay-impaired"
        assert(path.filename(file) == "live.pins.json","Expected selected stage-adjacent pins")
        local profile, artifacts = pins.TrialProfile, pins.ArtifactSha256
        assert((not flags.label or flags.label == label) and data.is_object(profile) and profile.Mode == mode and
               profile.Feature == "gameplay-trial" and profile.ProjectSchema == 3 and profile.FinalOffset == 57 and
               pin(profile.SupplementalGameplayProfileSha256) and data.is_object(artifacts) and
               pin(artifacts.client) and pin(artifacts.server) and pin(artifacts.worker) and pin(artifacts.module),
               "Missing selected schema 3 gameplay profile or selected role and guest pins")
        assert(pin(pins.TrialMismatchSha256) and pin(pins.TrialMismatchReleaseSha256) and
               pins.TrialMismatchSha256 ~= artifacts.client and pins.TrialMismatchSha256 ~= artifacts.server and
               pins.TrialMismatchSha256 ~= artifacts.worker and pins.TrialMismatchSha256 ~= artifacts.module,
               "Missing distinct selected schema 4 release pins")
        assert(hash.sha256(scenario):upper() == pins.ScenarioSha256,"Trial scenario changed")
        local profiles = import("tools.pipeline.domains.launch.trial_profile",opts)
        local reader = import("tools.pipeline.domains.launch.pins",opts)
        local routing = import("tools.pipeline.domains.launch.trial_routing",opts)
        assert(routing.integer_tokens(raw) and profiles.matches(ctx.root,profile,mode,data,reader),
               "Trial profile source or typed fields differ")
        assert(hash.sha256(file) == digest and hash.sha256(scenario):upper() == pins.ScenarioSha256,
               "Selected trial input changed before producer handoff")
    else
        assert(not pins.TrialProfile and not pins.TrialMismatchSha256 and not pins.TrialMismatchReleaseSha256,
               "Trial pins require explicit gameplay trial mode")
    end
    if mode == "ContactDenial" then
        assert(data.is_object(pins.ContactDenialSetupReview) and pin(pins.ContactDenialSetupSha256) and
               type(pins.ContactDenialSetupFile) == "string" and #pins.ContactDenialSetupFile > 0 and
               pins.ContactDenialSetupReview.VectorSha256 == flags["contact-denial-fixture-sha256"],
               "Missing independent setup pins for the selected ContactDenial fixture")
    else
        assert(not pins.ContactDenialSetupReview and not pins.ContactDenialSetupSha256 and not pins.ContactDenialSetupFile,
               "Contact setup pins require explicit ContactDenial mode")
    end
    if mode == "Full" then
        assert(data.is_object(pins.D29StartupSelection) and pin(pins.D29StartupSelectionSha256) and
               type(pins.D29StartupSelectionFile) == "string" and #pins.D29StartupSelectionFile > 0,
               "Missing original Full selection or review input")
    else
        assert(not pins.D29StartupSelection and not pins.D29StartupSelectionSha256 and not pins.D29StartupSelectionFile,
               "Full selection requires original Full mode")
    end
    local hook = ordinary(flags["connection-hooks"])
    local planner = ordinary(path.join(plan,"materialize.lua"))
    local reader = import("tools.pipeline.domains.launch.pins",opts)
    assert(type(pins.Commit) == "string" and #pins.Commit == 40 and pins.Commit:match("^[0-9a-f]+$") and
           data.is_array(pins.SourceInputs),"Missing reviewed product revision or source rows")
    local variant = flags.variant
    local registry_sha = flags["variant-registry-sha256"]
    local rejoin_steps = {
        ["crash-rejoin-inside-timeout"] = 14,
        ["crash-rejoin-moving-owner"] = 14,
        ["concurrent-same-player"] = 14
    }
    local incompatible = flags["incompatible-sha256"] and flags["incompatible-sha256"]:upper()
    local deadline_capture, verify_deadline_capture
    if pins.ProtocolDeadlineSelection ~= nil or pins.ProtocolDeadlineSelectionSha256 ~= nil or
       pins.ProtocolDeadlineSelectionFile ~= nil then
        local capture = import("tools.pipeline.domains.launch.capture",opts)
        local stage_run = path.directory(file)
        assert(capture.protocol_deadline_context(ctx) and mode == "Protocol" and flags.mode == "Protocol" and not compact and
               path.filename(file) == "live.pins.json" and
               path.directory(stage_run) == path.join(ctx.root,".data/testing/experiences/movement/multiplayer"),
               "Protocol deadline selection requires explicit Protocol and original stage-adjacent pins")
        for _,key in ipairs({"H11StartupSelection","H11StartupSelectionSha256","H11StartupSelectionFile",
            "D29StartupSelection","D29StartupSelectionSha256","D29StartupSelectionFile",
            "ContactDenialSetupReview","ContactDenialSetupSha256","ContactDenialSetupFile",
            "TrialProfile","TrialMismatchSha256","TrialMismatchReleaseSha256"}) do
            assert(pins[key] == nil,"Protocol deadline selection conflicts with another reviewed setup")
        end
        for _,key in ipairs({"ordinary-full-fixture-sha256","contact-denial-fixture-sha256",
            "variant","variant-registry-file","variant-registry-sha256","trial-mode"}) do
            assert(flags[key] == nil,"Protocol deadline selection conflicts with another selected route")
        end
        capture.protocol_deadline_paths(ctx.root,scenario,hook)
        local sources = import("tools.pipeline.domains.gameplay.session.sources",opts)
        local selection, sha, name = pins.ProtocolDeadlineSelection, pins.ProtocolDeadlineSelectionSha256,
                                     pins.ProtocolDeadlineSelectionFile
        assert(data.is_object(selection) and pin(sha) and type(name) == "string" and #name > 0,
               "Incomplete Protocol deadline selection pins")
        local review_file = path.absolute(name,ctx.root)
        assert(capture.protocol_deadline_review_path(ctx.root,review_file) == name,
               "Expected the pinned workspace-relative Protocol deadline review")
        local timeout = tonumber(flags["timeout-seconds"])
        local run = path.filename(stage_run)
        verify_deadline_capture = function()
            capture.protocol_deadline_environment()
            assert(not os.islink(file) and not os.islink(stage_run),"Linked Protocol deadline stage pins")
            local raw = sources.read(review_file,sha,false,4096)
            local review = data.decode(raw,"Protocol deadline review")
            local expected = capture.protocol_deadline_selection(ctx,review,data,pins,run,incompatible,timeout)
            capture.match_protocol_deadline_review(selection,expected)
        end
        deadline_capture = {selection=selection, reviewSha256=sha, pinsSha256=digest:upper()}
    end
    local function verify()
        assert(hash.sha256(file) == digest and hash.sha256(scenario):upper() == pins.ScenarioSha256 and
               hash.sha256(planner):upper() == pins.PlannerSha256 and hash.sha256(hook):upper() == pins.HookSha256 and
               pin(pins.ProtocolSha256) and pin(pins.SourceSha256) and pin(pins.StageManifestSha256),
               "Reviewed scenario, planner, hook, source, stage or protocol pins differ")
        assert(pin(pins.PrivateHelperSha256) and data.is_object(pins.RoleBuildSha256) and
               pin(pins.RoleBuildSha256.client) and pin(pins.RoleBuildSha256.server),
               "Missing packaged helper or role receipt pins")
        if flags["ordinary-full-fixture-sha256"] then
            assert(pins.ScenarioSha256 == flags["ordinary-full-fixture-sha256"],"Full fixture differs")
        end
        if mode == "ContactDenial" then
            local contact = import("tools.pipeline.domains.launch.contact",opts)
            local review = contact.setup(ctx.root,{["scenario-file"]=scenario,
                ["contact-denial-fixture-sha256"]=flags["contact-denial-fixture-sha256"],
                ["review-input"]=pins.ContactDenialSetupFile,["review-input-sha256"]=pins.ContactDenialSetupSha256},
                pins.SourceSha256,pins.HookSha256,data)
            for key,value in pairs(review) do
                assert(pins.ContactDenialSetupReview[key] == value,"Original contact setup differs at " .. key)
            end
            for key in pairs(pins.ContactDenialSetupReview) do
                assert(review[key] ~= nil,"Unexpected field in pinned contact setup")
            end
        end
        if mode == "Full" then
            local src = import("tools.pipeline.domains.gameplay.session.sources",opts)
            local raw = src.read(path.absolute(pins.D29StartupSelectionFile,ctx.root),
                                 pins.D29StartupSelectionSha256,false,4096)
            local selection = data.decode(raw,"original Full selection")
            for key,value in pairs(selection) do
                assert(pins.D29StartupSelection[key] == value,"Full selection changed at " .. key)
            end
            for key in pairs(pins.D29StartupSelection) do
                assert(selection[key] ~= nil,"Unexpected field in pinned Full selection")
            end
        end
        if mode == "LaneLimit" then
            local plan_sha,reader_sha = reader.lane_inputs(ctx.root)
            assert(pins.LaneLimitPlannerSha256 == plan_sha and pins.LaneLimitAdapterSha256 == reader_sha,
                   "LaneLimit planner or outcome reader differs from the reviewed pin")
        elseif mode == "Protocol" then
            assert(pin(incompatible) and data.is_object(pins.ArtifactSha256),"Missing reviewed protocol image")
            for _,digest in pairs(pins.ArtifactSha256) do
                assert(incompatible ~= digest,"Protocol image matches an ordinary artifact")
            end
            if verify_deadline_capture then verify_deadline_capture() end
        elseif mode == "RejoinVariant" then
            local path_to_registry = ordinary(flags["variant-registry-file"])
            assert(hash.sha256(path_to_registry):upper() == registry_sha,"Rejoin registry changed before read")
            local registry = data.read(path_to_registry)
            assert(hash.sha256(path_to_registry):upper() == registry_sha and
                   flags["variant-registry-sha256"] == registry_sha and
                   variant == flags.variant and registry.SchemaVersion == 1 and
                   registry.Scope == "windows-live-rejoin-variants" and registry.Experience == "movement" and
                   registry.TickRateHz == 60 and registry.InputLeadTicks == 6 and registry.TimeoutSeconds == 10 and
                   data.is_object(registry.Variants[variant]) and data.is_array(registry.Variants[variant].steps) and
                   #registry.Variants[variant].steps == rejoin_steps[variant] and data.is_object(registry.Variants[variant].scripts),
                   "Unknown or changed reviewed variant")
            return registry
        end
    end
    local registry = verify()
    return {mode=mode,trial=trial,trialRoot=trial and path.directory(file) or nil,
            pins=pins,pinsSha256=digest:upper(),scenario=scenario,verify=verify,
            compactRolePublicationSha256=compact,deadlineCapture=deadline_capture,
            variant=variant,registry=registry,variantRegistrySha256=registry_sha,incompatible=incompatible}
end

local function perform(ctx,flags,subject)
    local opts = {rootdir=ctx.root,anonymous=true}
    if ctx.command == "live-pin-capture" then
        return import("tools.pipeline.domains.launch.capture",opts).run(ctx,flags,subject)
    end
    assert(ctx.command == "live-session" and not ctx.offline,"Expected a live primary session")
    local record = ctx.launch_record
    record.phase = "validate-session-inputs"
    local mode = flags.mode or "Full"
    local timeout, frame_control = check_mode(ctx,flags,mode)
    local public = import("tools.pipeline.domains.launch.public",opts)
    local compact = public.compact_pin(ctx,flags,mode)
    local backend = import("tools.pipeline.backends." .. ctx.host .. ".launch",opts)
    if not backend.graphical_session() then refuse(ctx,"First graphical session requires Windows x64") end
    if ctx.host == "windows" then
        record.processPreflight = backend.process_preflight(ctx.root)
        if record.processPreflight then
            record.phase = "process-preflight"
            if record.processPreflight.status ~= "process-check-clear" then
                refuse(ctx,"Process preflight refused: " .. record.processPreflight.reason)
            end
            assert(not ctx.cancelled(), "Cancelled after process preflight")
            record.phase = "validate-session-inputs"
        end
    end
    local input = reviewed(ctx,flags,subject,mode,opts,compact)
    ctx.rejoinObserved = nil
    if mode == "Full" then
        -- Claims only. Never derive an exercise from a missing display flag.
        local full = import("tools.pipeline.domains.gameplay.plan.full",opts)
        input.fullClaim, input.displayMap = full.prepare(ctx,input,flags)
    end
    input.frame_control_requested = frame_control
    record.phase = "await-reviewed-session-provider"
    -- This fixed, repository-owned adapter is the only source of a reviewed plan.
    -- The opaque hook file is never imported, evaluated or included in receipts.
    local adapter = path.join(ctx.root,"tools/pipeline/domains/daybreak/launch.lua")
    if not os.isfile(adapter) or os.islink(adapter) then
        refuse(ctx,"Reviewed Daybreak connection, role admission and observation provider unavailable")
    end
    local owner = import("tools.pipeline.domains.daybreak.launch",opts)
    local prepare, trial, trial_data = owner.prepare
    if ctx.steady_initial_window_entry~=nil then
        prepare=import("tools.pipeline.domains.daybreak.steady_initial_entry",opts).select_prepare(ctx,mode,owner)
    end
    if mode == "ContactDenial" then
        prepare = owner.prepare_contact
        if type(prepare) ~= "function" then
            refuse(ctx,"ContactDenial is held pending the original fixture and observation owner release.")
        end
        local contact = import("tools.pipeline.domains.launch.contact",opts)
        local file = path.absolute(flags["pins-file"],ctx.root)
        local stageRun = path.directory(file)
        assert(path.filename(file) == "live.pins.json" and
               path.directory(stageRun) == path.join(ctx.root,".data/testing/experiences/movement/multiplayer"),
               "Expected original stage-adjacent contact pins")
        record.contactStageRun = path.filename(stageRun)
        input.contact = contact.selected(flags["contact-denial-fixture-sha256"],import("tools.pipeline.core.data",opts))
        trial_data = input.contact.data
    elseif input.trial then
        prepare = owner.prepare_trial
        if type(prepare) ~= "function" then
            refuse(ctx,"Supplemental gameplay collection awaits the reviewed Daybreak selected startup provider")
        end
        trial = import("tools.pipeline.domains.launch.trial_session",opts)
        trial_data = trial.codec(import("tools.pipeline.core.data",opts))
    end
    assert(type(prepare) == "function", "Missing reviewed session provider")
    local process = import("tools.pipeline.domains.launch.process",opts)
    local env = process.environment(ctx)
    public.bind_compact(ctx,env,compact)
    record.compactRolePublicationSha256 = compact
    process.prepare(ctx)
    local pins = import("tools.pipeline.domains.launch.pins",opts)
    local function source(phase)
        record.phase = "verify-session-source-" .. phase
        local actual = public.snapshot(ctx,process,process.environment(ctx),pins,phase)
        pins.verify_session_source(actual,input.pins)
        input.verify()
        record.phase = "verified-session-source-" .. phase
        record.source = record.source or {}
        record.source[phase] = {commit=actual.Commit,sha256=actual.SourceSha256,count=#actual.SourceInputs}
    end
    -- Keep Git work outside gameplay timing and after teardown on the success path.
    source("before")
    if trial then trial.bind_stage(ctx,input,process.environment(ctx),public,pins) end
    local roles = import("tools.pipeline.domains.launch.live_roles",opts)
    if input.mode == "RejoinVariant" then
        ctx.write_prefix = prefix_writer(ctx.root,import("tools.pipeline.core.data",opts))
    end
    local deadline = os.mclock() + timeout
    record.phase = "approved-session-preparation"
    local function session()
        local reviewed_inputs = {
            mode=mode, pinsSha256=input.pinsSha256, stageManifestSha256=input.pins.StageManifestSha256,
            protocolSha256=input.pins.ProtocolSha256, scenarioSha256=input.pins.ScenarioSha256,
            hookSha256=input.pins.HookSha256
        }
        local ok, provider = pcall(prepare,ctx,input,flags,deadline,trial_data)
        if not ok or type(provider) ~= "table" then
            record.reviewedSessionInputs = reviewed_inputs
            record.failureCode = record.failureCode or reason_codes.code(ctx.launch_failure or provider)
            refuse(ctx,"Approved session preparation failed")
        end
        if compact then
            local selected, verify = public.images(env), input.verify
            input.verify = function()
                assert(type(provider.images) == "table" and provider.images.client == selected.client and
                       provider.images.server == selected.server and provider.images.worker == selected.worker,
                       "Provider role images differ from explicit compact publication")
                return verify()
            end
        end
        -- A Hostless or steady run has no session collection to hand to the publisher.
        return roles.supervise(ctx,process,input,provider,deadline,
                               mode ~= "PendingConnection" and mode ~= "Steady")
    end
    local result, collection, host_selection
    if input.contact then
        local clock = import("tools.pipeline.domains.launch.contact_clock",opts)
        local closure = import("tools.pipeline.domains.launch.contact_closure",opts)
        closure.bind(ctx,input.contact)
        result,collection,host_selection = clock.run(ctx,process,deadline,session,input)
    else
        result,collection,host_selection = session()
    end
    assert(result == true,"Missing final session verdict")
    source("after")
    if mode == "Steady" then
        record.collectionScope = "windows-live-steady"
        record.phase = "publish-steady-result"
        local identity = import("tools.pipeline.domains.gameplay.session.identity",opts)
        local data = identity.codec(path.join(ctx.root,"tools/pipeline/domains/gameplay"),
                                    import("tools.pipeline.core.data",opts))
        import("tools.pipeline.domains.launch.collection",opts).publish_steady(ctx.work_dir,record,data)
        return result
    end
    if mode == "PendingConnection" then
        -- Its own scope. No reader of a normal session collection accepts it.
        record.collectionScope = "windows-live-pending-connection"
        return result
    end
    if input.trial then
        record.phase = "verify-final-trial-stage"
        trial.bind_stage(ctx,input,process.environment(ctx),public,pins)
        record.phase = "publish-original-trial-collection"
        record.trialCollection = trial.publish(ctx,input,trial_data,collection,host_selection)
        return result
    end
    record.phase = "publish-original-collection"
    local publisher = import("tools.pipeline.domains.launch.collection",opts)
    local core = import("tools.pipeline.core.data",opts)
    local fields,write = publisher.compose(ctx,input,collection,core)
    for key,value in pairs(fields) do record[key] = value end
    ctx.write_collection = write
    return result
end

-- The launcher reports only the phase for an unrecognized failure, so keep a fixed code.
function run(ctx,flags,subject)
    local ok, result = pcall(perform,ctx,flags,subject)
    if not ok then
        local record = ctx.launch_record
        if record then record.failureCode = record.failureCode or reason_codes.code(ctx.launch_failure or result) end
        raise("%s",tostring(result))
    end
    return result
end
