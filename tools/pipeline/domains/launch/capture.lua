-- Capture reviewed movement inputs, including explicitly selected trial stages. Never load a hook or start a session.
local json = import("core.base.json", {anonymous = true})
local subject_root = "experiences/movement/multiplayer"
local binary = {encoding = "binary"}

local function require_pin(ctx, condition, reason)
    if not condition then
        ctx.launch_failure = reason
        raise("%s", reason)
    end
end

local function phase(ctx, name)
    if ctx.launch_record then ctx.launch_record.phase = name end
    assert(ctx.cancelled() == false, "cancelled during pin capture")
end

local function destination(ctx, manifest)
    local folder = path.directory(manifest)
    local run = path.directory(folder)
    local base = ".data/testing/" .. subject_root
    assert(path.directory(run) == path.join(ctx.root, base) and path.filename(folder) == "stage" and
           path.filename(manifest) == "stage.json", "expected an existing multiplayer stage.json")
    local parent = ctx.root
    for part in (base .. "/" .. path.filename(run) .. "/stage"):gmatch("[^/]+") do
        parent = path.join(parent, part)
        require_pin(ctx, os.isdir(parent) and not os.islink(parent), "Missing or linked review stage")
    end
    require_pin(ctx, os.isfile(manifest) and not os.islink(manifest), "Missing or linked stage manifest")
    local output = path.join(run, "live.pins.json")
    require_pin(ctx, not os.exists(output) and not os.islink(output), "Preserving the existing live pin file")
    return output
end

local function dependencies(ctx, flags, pins, data, files)
    local function digest(file, label)
        require_pin(ctx, os.isfile(file) and not os.islink(file), "Missing or linked pin dependency: " .. label)
        local identity = pins.file_identity(file)
        require_pin(ctx, identity.length > 0, "Empty pin dependency: " .. label)
        return identity.sha256
    end
    local function read_pinned(file, label, sha)
        local raw = io.readfile(file,binary)
        require_pin(ctx, #raw > 0 and files.digest(raw) == sha, "Reviewed " .. label .. " changed during read")
        return data.decode(raw,label)
    end
    local dir = path.join(ctx.root, "tools/pipeline/domains/gameplay/plan")
    local scenario = path.absolute(flags["scenario-file"], ctx.root)
    local hook = path.absolute(flags["connection-hooks"], ctx.root)
    require_pin(ctx, scenario:match("%.json$"), "Expected a movement scenario JSON file")
    local result = {
        ScenarioSha256 = digest(scenario, "scenario"),
        PlannerSha256 = digest(path.join(dir, "materialize.lua"), "movement planner"),
        HookSha256 = digest(hook, "connection hooks")
    }
    require_pin(ctx, result.HookSha256 == flags["hook-sha256"]:upper(), "Reviewed hook digest differs")

    -- The archived receipt's digests identify its original inputs, not this JSON or Lua.
    local index = path.join(dir, "pins.json")
    local index_sha = digest(index, "movement plan pins")
    local reviewed = read_pinned(index,"movement plan pins",index_sha)
    local plan_pins = {index=index_sha}
    local function plan_input(name, file, key)
        local sha = digest(file, name)
        require_pin(ctx, type(reviewed[key]) == "string" and sha == reviewed[key]:upper(),
                    "Reviewed plan digest differs: " .. name)
        plan_pins[key] = sha
    end
    plan_input("stock scenario", path.join(dir, "stock.json"), "StockDigest")
    plan_input("display fences", path.join(dir, "display.json"), "DisplayDigest")
    plan_input("checkpoints", path.join(path.directory(dir), "compare/checkpoints.json"), "OracleDigest")
    -- Ordinary sessions can supply a distinct movement scenario. The selected
    -- session mode separately enforces stock-only policies where required.
    local plan = read_pinned(scenario,"movement scenario",result.ScenarioSha256)
    require_pin(ctx, data.is_object(plan) and plan.SchemaVersion == 1 and plan.Subject == subject_root and
                plan.Experience == "movement" and plan.Module == "movement-rust@0.1.0" and plan.TickRateHz == 60,
                "Unexpected movement scenario")

    local planner = path.join(ctx.root, "tools/pipeline/domains/daybreak/plan.lua")
    local adapter = path.join(ctx.root, "tools/pipeline/domains/daybreak/outcomes.lua")
    if os.exists(planner) or os.islink(planner) or os.exists(adapter) or os.islink(adapter) then
        result.LaneLimitPlannerSha256,result.LaneLimitAdapterSha256 = pins.lane_inputs(ctx.root)
    end
    return result, plan_pins
end

function match_protocol_deadline_review(actual, expected)
    for key,value in pairs(expected) do
        assert(actual[key] == value,"Protocol deadline review differs at " .. key)
    end
    for key in pairs(actual) do
        assert(expected[key] ~= nil,"Unexpected field in Protocol deadline review")
    end
end

function protocol_deadline_review_path(root, file)
    local relative = path.relative(file,root):gsub("\\","/")
    assert(relative ~= "" and relative ~= "." and not path.is_absolute(relative) and
           not ("/" .. relative .. "/"):find("/../",1,true),"Protocol deadline review must be in the workspace")
    return relative
end

function protocol_deadline_context(ctx)
    return ctx.host == "windows" and ctx.target == "windows" and ctx.host_arch == "x86_64" and
           ctx.target_arch == "x86_64" and ctx.can_execute == true and not ctx.slot and not ctx.data_root and not ctx.offline
end

function protocol_deadline_environment()
    local environment = os.getenvs()
    assert(type(environment) == "table","Protocol deadline process environment unavailable")
    local mixed = {
        WRECKSHOP_FRAME_CONTROL=true, WRECKSHOP_PAIRED_READY=true,
        WRECKSHOP_LOCAL_QUALIFICATION=true, WRECKSHOP_PHASE_TIMING=true,
        WRECKSHOP_LIVE_UPDATE_TIMING=true
    }
    for key in pairs(environment) do
        assert(type(key) == "string","Invalid Protocol deadline environment key")
        local name = key:upper()
        assert(not mixed[name] and not name:match("^WRECKSHOP_.*_SELECTION$"),
               "Protocol deadline selection conflicts with an inherited setup")
    end
end

function protocol_deadline_paths(root, scenario, hook)
    assert(scenario == path.join(root,"tools/pipeline/domains/gameplay/plan/stock.json") and
           hook == path.join(root,"tools/pipeline/domains/daybreak/connection.lua"),
           "Protocol deadline capture requires stock and the owned connection hook")
end

function protocol_deadline_selection(ctx, review, data, pins, run, incompatible, timeout)
    assert(data.is_object(review) and data.is_object(pins.ArtifactSha256) and
           data.is_object(pins.RoleBuildSha256),"Missing Protocol deadline review or staged role pins")
    local artifacts, receipts = pins.ArtifactSha256, pins.RoleBuildSha256
    local expected = {
        SourceSha256=pins.SourceSha256, ScenarioSha256=pins.ScenarioSha256, PlannerSha256=pins.PlannerSha256,
        HookSha256=pins.HookSha256, ProtocolSha256=pins.ProtocolSha256, StageManifestSha256=pins.StageManifestSha256,
        ClientSha256=artifacts.client, ServerSha256=artifacts.server, WorkerSha256=artifacts.worker,
        ModuleSha256=artifacts.module, PrivateHelperSha256=pins.PrivateHelperSha256,
        ClientBuildSha256=receipts.client, ServerBuildSha256=receipts.server, IncompatibleSha256=incompatible,
        IncompatibleBuildSha256=review.IncompatibleBuildSha256
    }
    local sources = import("tools.pipeline.domains.gameplay.session.sources",{rootdir=ctx.root,anonymous=true})
    for _, key in ipairs({"SourceSha256","ScenarioSha256","PlannerSha256","HookSha256","ProtocolSha256",
                          "StageManifestSha256","ClientSha256","ServerSha256","WorkerSha256","ModuleSha256",
                          "PrivateHelperSha256","ClientBuildSha256","ServerBuildSha256","IncompatibleSha256",
                          "IncompatibleBuildSha256"}) do
        assert(sources.pin(expected[key]),"Missing Protocol deadline capture digest: " .. key)
    end
    assert(type(timeout) == "number" and timeout % 1 == 0 and timeout >= 10 and timeout <= 3600 and
           type(pins.Commit) == "string" and #pins.Commit == 40 and pins.Commit:match("^[0-9a-f]+$"),
           "Invalid Protocol deadline capture bounds or revision")
    for _, digest in pairs(artifacts) do
        assert(incompatible ~= digest,"Protocol deadline capture requires a distinct incompatible image")
    end
    expected.SchemaVersion,expected.Kind,expected.Mode = 1,"SupervisedProtocolDeadlineCapture","Protocol"
    expected.Role,expected.Attempt,expected.StageRun,expected.Commit = "Host",1,run,pins.Commit
    local first, last, limit = review.FirstTick, review.LastTick, review.MaxPoints
    assert(type(first) == "number" and type(last) == "number" and sources.positive(first) and
           sources.positive(last) and last - first >= 2 and last - first <= 15 and
           type(limit) == "number" and limit % 1 == 0 and limit >= 1 and limit <= 512,
           "Invalid absolute Protocol deadline window or point bound")
    expected.FirstTick,expected.LastTick,expected.MaxPoints = first,last,limit
    expected.FirstAnchorOffset,expected.LastAnchorOffset,expected.TimeoutSeconds = 61,63,timeout
    match_protocol_deadline_review(review,expected)
    return expected
end

-- Embed the one independently reviewed setup the caller selected. Its bytes match the
-- caller's pin and its terms match these inputs. Capture never writes a review itself.
function reviewed_setup(ctx, flags, inputs, source, data, stage)
    local opts = {rootdir = ctx.root, anonymous = true}
    if not flags["review-input"] and not flags["contact-denial-fixture-sha256"] then return nil end
    local file = path.absolute(flags["review-input"],ctx.root)
    local relative = path.relative(file,ctx.root):gsub("\\","/")
    if flags["contact-denial-fixture-sha256"] then
        local review,sha = import("tools.pipeline.domains.launch.contact",opts).setup(
            ctx.root,flags,source.SourceSha256,inputs.HookSha256,data)
        return {ContactDenialSetupReview=review,ContactDenialSetupSha256=sha,ContactDenialSetupFile=relative},sha,"contact"
    end
    local raw,sha = import("tools.pipeline.domains.gameplay.session.sources",opts).read(
        file,flags["review-input-sha256"]:upper(),false,4096)
    local supplied = data.decode(raw,"startup review")
    if data.is_object(supplied) and supplied.Kind == "SupervisedProtocolDeadlineCapture" then
        require_pin(ctx,protocol_deadline_context(ctx) and stage and not flags["trial-mode"] and
                    not flags["compact-role-publication-sha256"],
                    "Protocol deadline capture requires ordinary staged publications")
        protocol_deadline_environment()
        relative = protocol_deadline_review_path(ctx.root,file)
        protocol_deadline_paths(ctx.root,path.absolute(flags["scenario-file"],ctx.root),
                                path.absolute(flags["connection-hooks"],ctx.root))
        local pins = {
            Commit=source.Commit, SourceSha256=source.SourceSha256, ScenarioSha256=inputs.ScenarioSha256,
            PlannerSha256=inputs.PlannerSha256, HookSha256=inputs.HookSha256,
            ProtocolSha256=stage.ProjectIdentity.ProtocolSha256, StageManifestSha256=stage.ManifestSha256,
            ArtifactSha256=stage.ArtifactSha256, PrivateHelperSha256=stage.PrivateHelper.sha256,
            RoleBuildSha256={client=stage.PrivateHelper.client,server=stage.PrivateHelper.server}
        }
        local review = protocol_deadline_selection(ctx,supplied,data,pins,path.filename(stage.RunPath),
                                                   supplied.IncompatibleSha256,supplied.TimeoutSeconds)
        return {ProtocolDeadlineSelection=review,ProtocolDeadlineSelectionSha256=sha,
                ProtocolDeadlineSelectionFile=relative},sha,"Protocol deadline"
    end
    if data.is_object(supplied) and supplied.Kind == "SupervisedH11" then
        require_pin(ctx,not flags["trial-mode"] and path.absolute(flags["scenario-file"],ctx.root) ==
                    path.join(ctx.root,"tools/pipeline/domains/gameplay/plan/stock.json"),
                    "H11 review requires the original ordinary stock scenario")
        local review = import("tools.pipeline.domains.launch.status",opts).h11_selection(supplied,
            {ScenarioSha256=inputs.ScenarioSha256,SourceSha256=source.SourceSha256,HookSha256=inputs.HookSha256},data)
        return {H11StartupSelection=review,H11StartupSelectionSha256=sha,H11StartupSelectionFile=relative},sha,"H11"
    end
    local review,full_sha = import("tools.pipeline.domains.gameplay.plan.full",opts).capture_selection(ctx,flags,inputs,source)
    return {D29StartupSelection=review,D29StartupSelectionSha256=full_sha,D29StartupSelectionFile=relative},full_sha,"Full"
end

function run(ctx, flags, subject)
    phase(ctx, "check-pin-request")
    assert(ctx.command == "live-pin-capture", "unexpected pin command")
    local trial_mode = flags["trial-mode"]
    for _, key in ipairs({"trial-profile-sha256","trial-mismatch-release","trial-mismatch-release-sha256"}) do
        require_pin(ctx,(flags[key] ~= nil) == (trial_mode ~= nil),"Trial inputs require a matched profile and independently reviewed release")
    end
    assert(#flags.commit == 40 and flags.commit:match("^[0-9a-f]+$"), "expected a full reviewed revision")
    local opts = {rootdir = ctx.root, anonymous = true}
    local process = import("tools.pipeline.domains.launch.process", opts)
    local public = import("tools.pipeline.domains.launch.public", opts)
    local pins = import("tools.pipeline.domains.launch.pins", opts)
    local data = import("tools.pipeline.core.data", opts)
    local manifest = path.absolute(subject, ctx.root)
    local output = destination(ctx, manifest)
    require_pin(ctx, (data.read(manifest).trial ~= nil) == (trial_mode ~= nil), "Invalid trial stage selection")
    local env = process.environment(ctx)
    local trial = public.trial_route(ctx,env,path.filename(path.directory(path.directory(manifest))),trial_mode)
    if trial then
        require_pin(ctx,path.absolute(flags["scenario-file"],ctx.root) == path.join(ctx.root,"tools/pipeline/domains/gameplay/plan/stock.json"),
                    "Trial capture requires the reviewed stock scenario")
    end
    local compact = public.compact_pin(ctx,flags)
    public.bind_compact(ctx,env,compact)
    local roles, images = {}, public.images(env,trial)
    local packages = import("tools.pipeline.domains.launch.stage",opts)
    for role, image in pairs(images) do
        roles[role] = path.relative(image, ctx.root):gsub("\\", "/")
    end
    local function verify_stage()
        local observed = pins.verify_stage(ctx.root, manifest, roles, public.stage_target(env), trial, nil, compact)
        assert(data.is_object(observed.PrivateHelper),"Missing staged role package identity")
        packages.package_identity(ctx,env,images,observed.PrivateHelper)
        if trial then
            import("tools.pipeline.core.build",opts).private_role(ctx,env,path.join(ctx.root,trial.mismatchClient),
                                                                observed.PrivateHelper.sha256)
        end
        pins.verify_identity(observed.ProjectIdentity, flags["protocol-sha256"])
        return observed
    end
    local function verify_source(pass)
        phase(ctx, "capture-source-" .. pass)
        local observed, rows = public.snapshot(ctx, process, env, pins, pass)
        phase(ctx, "verify-source-" .. pass)
        pins.verify_source(observed, flags.commit, flags["source-sha256"])
        return observed, rows
    end

    local function verify_trial(stage,source)
        local profiles = import("tools.pipeline.domains.launch.trial_profile",opts)
        local release = import("tools.pipeline.domains.launch.trial_release",opts)
        local profile = profiles.capture(ctx.root,trial,pins)
        require_pin(ctx,profile.SupplementalGameplayProfileSha256 == flags["trial-profile-sha256"]:upper(),
                    "Gameplay trial profile differs from its independently reviewed pin")
        return profile,release.verify(ctx,flags,trial,stage,source)
    end
    local source, rows = verify_source("before")
    phase(ctx, "capture-stage-and-inputs")
    local stage = verify_stage()
    local inputs, plan_pins = dependencies(ctx, flags, pins, data, env.files)
    local profile, release
    if trial then profile,release = verify_trial(stage,source) end
    local setup,setup_sha,setup_kind = reviewed_setup(ctx,flags,inputs,source,data,stage)
    local function verify_final(latest_source, latest_rows)
        phase(ctx, "recheck-pin-inputs")
        if compact then public.bind_compact(ctx,env,compact) end
        local current = verify_stage()
        assert(rows == latest_rows and current.ManifestSha256 == stage.ManifestSha256,
               "source or stage changed during pin capture")
        local latest, latest_plan = dependencies(ctx, flags, pins, data, env.files)
        for key, value in pairs(inputs) do assert(latest[key] == value, "pin input changed: %s", key) end
        for key in pairs(latest) do assert(inputs[key], "pin input appeared: %s", key) end
        for key, value in pairs(plan_pins) do
            assert(latest_plan[key] == value, "reviewed movement plan pin changed: %s", key)
        end
        if trial then
            local current_profile,current_release = verify_trial(current,latest_source)
            assert(current_profile.SupplementalGameplayProfileSha256 == profile.SupplementalGameplayProfileSha256 and
                   current_release.TrialMismatchSha256 == release.TrialMismatchSha256 and
                   current_release.TrialMismatchReleaseSha256 == release.TrialMismatchReleaseSha256,
                   "Gameplay trial profile or distinct mismatch release changed during capture")
        end
        if setup then
            local _,current_sha = reviewed_setup(ctx,flags,latest,latest_source,data,current)
            require_pin(ctx,current_sha == setup_sha,"Original " .. setup_kind .. " setup changed during capture")
        end
    end
    local document = {
        Commit = source.Commit, SourceSha256 = source.SourceSha256,
        CompactRolePublicationSha256 = compact,
        ProtocolSha256 = stage.ProjectIdentity.ProtocolSha256, ArtifactSha256 = stage.ArtifactSha256,
        PrivateHelperSha256 = stage.PrivateHelper.sha256,
        RoleBuildSha256 = {client=stage.PrivateHelper.client,server=stage.PrivateHelper.server},
        RoleArtifacts = stage.Programs, StageManifestSha256 = stage.ManifestSha256, StageFiles = stage.Files
    }
    if trial then
        document.TrialProfile = profile
        document.TrialMismatchSha256 = release.TrialMismatchSha256
        document.TrialMismatchReleaseSha256 = release.TrialMismatchReleaseSha256
    end
    for key, value in pairs(setup or {}) do document[key] = value end
    for key, value in pairs(inputs) do document[key] = value end
    -- Retain exactly the ordered path, status, byte count and digest rows used by SourceSha256.
    local text = '{"SourceInputs":' .. rows .. ',' .. json.encode(document, {pure = true}):sub(2) .. "\n"
    local encoded = data.decode(text, "live.pins.json")
    assert(data.is_array(encoded.SourceInputs) and #encoded.SourceInputs == #source.SourceInputs, "incomplete source pins")
    local sha = env.files.digest(text)
    local locks = path.join(ctx.root, ".data/locks")
    assert(not os.islink(locks), "linked pin claim directory")
    local claim = path.join(locks, "live-pins-" .. env.files.digest(path.filename(stage.RunPath)) .. ".lock")
    local result = env.files.exclusive(claim, function ()
        phase(ctx, "publish-live-pins")
        local helper = process.prepare(ctx)
        local latest_source, latest_rows = verify_source("after")
        local pending = path.join(ctx.work_dir,"pending-pins.json")
        assert(not os.exists(pending) and not os.islink(pending),"Prior pending pin document")
        io.writefile(pending, text, binary)
        local publication = process.run(ctx,{argv={helper,"publish-pins",pending,stage.RunPath,sha},
            dir=path.join(ctx.work_dir,"publish-pins"), cwd=ctx.root, timeout_ms=30000, verify=function ()
                verify_final(latest_source, latest_rows)
                phase(ctx, "publish-live-pins")
                assert(destination(ctx, manifest) == output, "live pin destination changed")
                assert(pins.file_identity(pending).sha256 == sha,"Pending pin bytes changed")
            end})
        phase(ctx,"verify-published-pins")
        local written = pins.file_identity(output)
        assert(written.length == #text and written.sha256 == sha, "published pin bytes differ")
        ctx.launch_record.pinCommitted = true
        if #publication.stderr > 0 then
            require_pin(ctx,false,"Live pins committed, pending-name cleanup incomplete")
        end
        return {PinsFile = output, Sha256 = written.sha256}
    end)
    print("%s", json.encode(result, {pure = true}))
    return result
end
