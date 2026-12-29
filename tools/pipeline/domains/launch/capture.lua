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

local function dependencies(ctx, flags, pins, data)
    local function digest(file, label)
        require_pin(ctx, os.isfile(file) and not os.islink(file), "Missing or linked pin dependency: " .. label)
        local identity = pins.file_identity(file)
        require_pin(ctx, identity.length > 0, "Empty pin dependency: " .. label)
        return identity.sha256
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
    digest(index, "movement plan pins")
    local reviewed = data.read(index)
    local function plan_input(name, file, key)
        local sha = digest(file, name)
        require_pin(ctx, type(reviewed[key]) == "string" and sha == reviewed[key]:upper(),
                    "Reviewed plan digest differs: " .. name)
    end
    plan_input("stock scenario", path.join(dir, "stock.json"), "StockDigest")
    plan_input("display fences", path.join(dir, "display.json"), "DisplayDigest")
    plan_input("checkpoints", path.join(path.directory(dir), "compare/checkpoints.json"), "OracleDigest")
    -- Ordinary sessions can supply a distinct movement scenario. The selected
    -- session mode separately enforces stock-only policies where required.
    local plan = data.read(scenario)
    require_pin(ctx, data.is_object(plan) and plan.SchemaVersion == 1 and plan.Subject == subject_root and
                plan.Experience == "movement" and plan.Module == "movement-rust@0.1.0" and plan.TickRateHz == 60,
                "Unexpected movement scenario")

    local planner = path.join(ctx.root, "tools/pipeline/domains/daybreak/plan.lua")
    local adapter = path.join(ctx.root, "tools/pipeline/domains/daybreak/outcomes.lua")
    if os.exists(planner) or os.islink(planner) or os.exists(adapter) or os.islink(adapter) then
        result.LaneLimitPlannerSha256,result.LaneLimitAdapterSha256 = pins.lane_inputs(ctx.root)
    end
    return result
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
    local roles, images = {}, public.images(env,trial)
    local packages = import("tools.pipeline.domains.launch.stage",opts)
    for role, image in pairs(images) do
        roles[role] = path.relative(image, ctx.root):gsub("\\", "/")
    end
    local function verify_stage()
        local observed = pins.verify_stage(ctx.root, manifest, roles, public.stage_target(env), trial)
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
    local inputs = dependencies(ctx, flags, pins, data)
    local profile, release
    if trial then profile,release = verify_trial(stage,source) end
    local contact,full,setup,setup_sha
    if flags["contact-denial-fixture-sha256"] then
        contact = import("tools.pipeline.domains.launch.contact",opts)
        setup,setup_sha = contact.setup(ctx.root,flags,source.SourceSha256,inputs.HookSha256,data)
    elseif flags["review-input"] then
        full = import("tools.pipeline.domains.gameplay.plan.full",opts)
        setup,setup_sha = full.capture_selection(ctx,flags,inputs,source)
    end
    local latest_source, latest_rows = verify_source("after")
    phase(ctx, "recheck-pin-inputs")
    local current = verify_stage()
    assert(rows == latest_rows and current.ManifestSha256 == stage.ManifestSha256,
           "source or stage changed during pin capture")
    local latest = dependencies(ctx, flags, pins, data)
    for key, value in pairs(inputs) do assert(latest[key] == value, "pin input changed: %s", key) end
    for key in pairs(latest) do assert(inputs[key], "pin input appeared: %s", key) end
    local document = {
        Commit = source.Commit, SourceSha256 = source.SourceSha256,
        ProtocolSha256 = stage.ProjectIdentity.ProtocolSha256, ArtifactSha256 = stage.ArtifactSha256,
        PrivateHelperSha256 = stage.PrivateHelper.sha256,
        RoleBuildSha256 = {client=stage.PrivateHelper.client,server=stage.PrivateHelper.server},
        RoleArtifacts = stage.Programs, StageManifestSha256 = stage.ManifestSha256, StageFiles = stage.Files
    }
    if trial then
        local current_profile,current_release = verify_trial(current,latest_source)
        assert(current_profile.SupplementalGameplayProfileSha256 == profile.SupplementalGameplayProfileSha256 and
               current_release.TrialMismatchSha256 == release.TrialMismatchSha256 and
               current_release.TrialMismatchReleaseSha256 == release.TrialMismatchReleaseSha256,
               "Gameplay trial profile or distinct mismatch release changed during capture")
        document.TrialProfile = profile
        document.TrialMismatchSha256 = release.TrialMismatchSha256
        document.TrialMismatchReleaseSha256 = release.TrialMismatchReleaseSha256
    end
    if contact then
        local _,current_sha = contact.setup(ctx.root,flags,latest_source.SourceSha256,latest.HookSha256,data)
        require_pin(ctx,current_sha == setup_sha,"Original contact setup changed during capture")
        document.ContactDenialSetupReview = setup
        document.ContactDenialSetupSha256 = setup_sha
        document.ContactDenialSetupFile = path.relative(path.absolute(flags["review-input"],ctx.root),ctx.root):gsub("\\","/")
    elseif full then
        local _,current_sha = full.capture_selection(ctx,flags,latest,latest_source)
        require_pin(ctx,current_sha == setup_sha,"Original Full setup changed during capture")
        document.D29StartupSelection = setup
        document.D29StartupSelectionSha256 = setup_sha
        document.D29StartupSelectionFile = path.relative(path.absolute(flags["review-input"],ctx.root),ctx.root):gsub("\\","/")
    end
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
        assert(pins.file_identity(manifest).sha256 == stage.ManifestSha256, "stage changed before publishing pins")
        if full then
            local _,current_sha = full.capture_selection(ctx,flags,dependencies(ctx,flags,pins,data),latest_source)
            require_pin(ctx,current_sha == setup_sha,"Original Full setup changed before publication")
        end
        packages.package_identity(ctx,env,images,stage.PrivateHelper)
        assert(destination(ctx, manifest) == output, "live pin destination changed")
        local pending = path.join(ctx.work_dir,"pending-pins.json")
        assert(not os.exists(pending) and not os.islink(pending),"Prior pending pin document")
        io.writefile(pending, text, binary)
        assert(pins.file_identity(pending).sha256 == sha,"Pending pin bytes changed")
        local publication = process.run(ctx,{argv={process.prepare(ctx),"publish-pins",pending,stage.RunPath},
            dir=path.join(ctx.work_dir,"publish-pins"), cwd=ctx.root, timeout_ms=30000})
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
