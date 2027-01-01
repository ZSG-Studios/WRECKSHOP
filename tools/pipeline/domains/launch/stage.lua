-- Only stage published role identities, the checked guest and the two project roots.
local json = import("core.base.json", {anonymous = true})
local binary = {encoding = "binary"}
local subject_root = "experiences/movement/multiplayer"
local guest = ".data/exports/addons/rust/movement/addon.wasm"
local profiles = {"experience.toml", "shared/profile.toml", "client/profile.toml", "server/profile.toml"}
local roles = {"client", "server", "worker"}

-- The helper is a published sibling, not a fourth gameplay role. Record
-- Build's observations separately from the independently reviewed setup pin.
function package_identity(ctx,env,images,expected)
    local private = import("tools.pipeline.domains.build.private_files",{rootdir=ctx.root,anonymous=true})
    local client = private.role(ctx,env,images.client,expected and expected.sha256)
    local server = private.role(ctx,env,images.server,client.sha256)
    assert(not expected or (expected.sha256 == client.sha256 and expected.client == client.receiptSha256 and
           expected.server == server.receiptSha256),"Changed role package or private helper")
    return {sha256=client.sha256,client=client.receiptSha256,server=server.receiptSha256}
end

local function owned_run(root, subject, allow_missing)
    local run = path.absolute(subject, root)
    local name = path.filename(run)
    local tail = name:match("^%d%d%d%d%-%d%d%-%d%d_%d%d%-%d%d%-%d%d(.*)$")
    if tail and tail:sub(1, 1) == "_" then tail = tail:match("^_%d%d+(.*)$") end
    assert(tail and (tail == "" or (tail:match("^%-[a-z0-9][a-z0-9%-]*$") and
           not tail:find("--", 1, true) and tail:sub(-1) ~= "-")), "invalid multiplayer run name")
    local relative = ".data/testing/" .. subject_root .. "/" .. name
    assert(run == path.join(root, relative), "supply an owned primary multiplayer run")
    local current = root
    for segment in relative:gmatch("[^/]+") do
        current = path.join(current, segment)
        assert(not os.islink(current) and (os.isdir(current) or (allow_missing and not os.exists(current))),
               "missing, linked or non-directory multiplayer run path")
    end
    return run, name
end

local function fresh(location)
    assert(not os.exists(location) and not os.islink(location), "refusing an existing stage output %s", location)
end

local function source(root, relative)
    local current = root
    for name in relative:gmatch("[^/]+") do
        assert(name ~= "." and name ~= "..", "invalid stage input path")
        current = path.join(current, name)
        assert(not os.islink(current), "linked stage input %s", relative)
    end
    assert(os.isfile(current), "missing stage input %s", relative)
    return current
end

local function capture(ctx, env, pins, images, trial, expected)
    local programs, files, inputs = {}, {}, {}
    for _, role in ipairs(roles) do
        local relative = path.relative(images[role], ctx.root):gsub("\\", "/")
        assert(not trial or trial.programs[role] == relative, "trial role path differs from published " .. role)
        local image = pins.file_identity(source(ctx.root, relative))
        assert(image.length > 0, "empty built %s artifact", role)
        table.insert(programs, {role = role, workspacePath = relative, length = image.length, sha256 = image.sha256})
    end
    local function add(project, relative)
        if not inputs[relative] then
            local content = io.readfile(source(ctx.root, relative), binary)
            assert(#content > 0, "empty staging input %s", relative)
            inputs[relative] = {content = content, sha256 = env.files.digest(content)}
        end
        local input = inputs[relative]
        table.insert(files, {path = project .. "/" .. relative, workspacePath = relative,
                             length = #input.content, sha256 = input.sha256})
    end
    -- Movement also needs the Blank-to-Begin definitions. Blank alone stays guest-free.
    for _, project in ipairs({"blank", "movement"}) do
        for _, profile in ipairs(profiles) do add(project, "experiences/blank/" .. profile) end
    end
    for _, profile in ipairs(profiles) do add("movement", "experiences/movement/" .. profile) end
    for _, profile in ipairs({"addon.toml", "client/profile.toml", "server/profile.toml"}) do
        add("movement", "addons/rust/movement/" .. profile)
    end
    add("movement", guest)
    assert(inputs[guest].sha256 == expected:upper(), "primary Rust movement export differs from verified SHA-256")
    return programs, files, inputs
end

local function unchanged(pins, file, expected)
    local current = pins.file_identity(file)
    assert(current.length == expected.length and current.sha256 == expected.sha256,
           "stage input changed during capture %s", expected.workspacePath)
end

-- Called under the run claim. Keep a failed candidate at its original pending path.
function publish_pending(pending, stage, manifest_sha, file_hash)
    assert(os.isdir(pending) and not os.islink(pending) and
           file_hash(path.join(pending, "stage.json")) == manifest_sha,
           "pending stage changed before publication")
    fresh(stage)
    os.mv(pending, stage)
end

function run(ctx, flags, subject)
    local function phase(value)
        if ctx.launch_record then ctx.launch_record.phase = value end
    end
    phase("check-stage-request")
    assert(ctx.command == "live-stage" and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
           "live-stage requires the primary workspace")
    local expected = flags["guest-sha256"]
    assert(type(expected) == "string" and #expected == 64 and expected:match("^%x+$"),
           "supply the verified guest SHA-256")
    local run_dir, name = owned_run(ctx.root, subject, ctx.host == "windows")
    local stage = path.join(run_dir, "stage")
    fresh(stage)
    assert(not ctx.cancelled(), "cancelled before staging")
    local opts = {rootdir = ctx.root, anonymous = true}
    local process = import("tools.pipeline.domains.launch.process", opts)
    local public = import("tools.pipeline.domains.launch.public", opts)
    local pins = import("tools.pipeline.domains.launch.pins", opts)
    local routing = import("tools.pipeline.domains.launch.trial_routing", opts)
    local data = import("tools.pipeline.core.data", opts)
    local env = process.environment(ctx)
    phase("resolve-stage-roles")
    local target = public.stage_target(env)
    local trial
    if flags["trial-mode"] then
        trial = public.trial_route(ctx,env,name,flags["trial-mode"])
    end
    local compact = public.compact_pin(ctx,flags)
    public.bind_compact(ctx,env,compact)
    local images = public.images(env, trial)
    local locks = path.join(ctx.root, ".data", "locks")
    assert(not os.islink(locks), "linked stage claim directory")
    local claim = path.join(locks, "live-stage-" .. env.files.digest(name) .. ".lock")
    local result = env.files.exclusive(claim, function ()
        fresh(stage)
        phase("verify-stage-inputs")
        local programs, files, inputs = capture(ctx, env, pins, images, trial, expected)
        local manifest = {schema = 1, subject = subject_root, run = name, roleTarget = target,
                          privateHelper = package_identity(ctx,env,images),
                          projectRoots = {blank = "blank", movement = "movement"}, programs = programs, files = files}
        manifest.compactRolePublicationSha256 = compact
        if trial then manifest.trial = routing.stage_fields(trial) end
        assert(routing.check_stage(manifest, trial))
        assert(not ctx.cancelled(), "cancelled before writing stage")
        phase("allocate-stage-run")
        assert(owned_run(ctx.root, subject, ctx.host == "windows") == run_dir)
        env.files.directory(run_dir)
        assert(owned_run(ctx.root, subject) == run_dir)
        fresh(stage)
        phase("copy-stage-inputs")
        local pending = path.join(run_dir, "stage-pending-" .. hash.uuid4():gsub("%-", ""):lower())
        fresh(pending)
        os.mkdir(pending)
        for _, row in ipairs(files) do
            local destination = path.join(pending, row.path)
            os.mkdir(path.directory(destination))
            fresh(destination)
            io.writefile(destination, inputs[row.workspacePath].content, binary)
        end
        local record = path.join(pending, "stage.json")
        local serialized = json.encode(manifest, {pure = true}) .. "\n"
        local manifest_sha = env.files.digest(serialized)
        fresh(record)
        io.writefile(record, serialized, binary)
        phase("verify-stage-copies")
        assert(env.files.file_hash(record) == manifest_sha, "pending stage manifest changed")
        assert(routing.check_stage(data.read(record), trial))
        for _, row in ipairs(programs) do unchanged(pins, source(ctx.root, row.workspacePath), row) end
        for _, row in ipairs(files) do
            unchanged(pins, source(ctx.root, row.workspacePath), row)
            unchanged(pins, source(pending, row.path), row)
        end
        assert(#env.files.entries(pending) == #files + 1, "unexpected pending stage contents")
        pins.check_layout(pending,files)
        phase("verify-pending-stage")
        assert(os.isdir(pending) and not os.islink(pending), "expected an ordinary pending stage")
        local paths = {}
        for _, row in ipairs(programs) do paths[row.role] = row.workspacePath end
        local checked = pins.verify_pending_stage(ctx.root,record,paths,target,trial,compact)
        assert(checked.ManifestSha256 == manifest_sha and checked.ArtifactSha256.module == expected:upper(),
               "pending stage identity differs")
        if compact then public.bind_compact(ctx,env,compact) end
        package_identity(ctx,env,images,manifest.privateHelper)
        local published = {StageDirectory = stage, BlankRoot = path.join(stage, "blank"),
                           MovementRoot = path.join(stage, "movement"), Client = images.client,
                           Server = images.server, Worker = images.worker, Manifest = path.join(stage, "stage.json")}
        phase("publish-stage")
        assert(owned_run(ctx.root, subject) == run_dir and not ctx.cancelled(), "cancelled before publishing stage")
        publish_pending(pending, stage, manifest_sha, env.files.file_hash)
        return published
    end)
    print("%s", json.encode(result, {pure = true}))
    return result
end
