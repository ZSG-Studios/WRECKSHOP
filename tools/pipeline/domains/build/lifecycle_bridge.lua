-- The helper runs on the build host. Dependencies and binary location come from the host backend.
local json = import("core.base.json")

function module(ctx, name)
    return import("tools.pipeline.domains.build." .. name, {rootdir = ctx.root})
end

local function binding(ctx, name)
    return import("tools.pipeline.backends." .. ctx.host .. "." .. name, {rootdir=ctx.root,anonymous=true})
end

function platform_input(ctx, key, value)
    return binding(ctx,"build").platform_input(key,value)
end

function reference_pin(ctx, name)
    local folder = binding(ctx,"build").reference_pins(ctx.root)
    return json.loadfile(path.join(folder,name .. ".json"))
end

function slot_directory(ctx)
    if binding(ctx,"build").slot_review then return "native-xmake" end
    return reference_pin(ctx,"packages").xmake.Directory
end

function admission(ctx,request,command)
    local backend = binding(ctx,"build")
    local ok,reason = binding(ctx,"verification").slot_supported(ctx.host_arch,command)
    assert(ok,reason or "selected driver requires a qualified native backend")
    if backend.slot_review then
        local supported,why = backend.slot_supported(ctx.host_arch,command)
        assert(supported,why or "unavailable selected command")
        local tools,scope = backend.slot_review(ctx,request)
        assert(tools and scope,"missing approved native tools")
        request.scopeSha = scope
        module(ctx,"slot_install").preflight(ctx,command,tools)
        return tools
    end
    request.scopeSha = module(ctx,"slot_private").preflight(ctx,request,command)
end

function driver(ctx,request,tool,reviewed)
    local e = tool.env
    local program
    if reviewed then
        assert(e.git == reviewed.git.path and e.linker == reviewed.linker.path and
               e.files.file_hash(e.git) == reviewed.git.sha256 and e.files.file_hash(e.linker) == reviewed.linker.sha256 and
               e.files.file_hash(reviewed.xmake.path) == reviewed.xmake.sha256,"selected bootstrap image changed")
        program = reviewed.xmake.path
    else
        module(ctx,"installation").verify(e,false,{xmake=true})
        program = path.join(e.paths.xmake, e.packages.xmake.Probe)
    end
    request.program, request.programSha = program,e.files.file_hash(program)
    request.helperSha, request.helperId = tool.digest, tool.helper_id
end

function prepare(ctx, configure)
    assert(ctx.host == ctx.target and ctx.host_arch == ctx.target_arch, "native host required")
    assert(not ctx.cancelled or not ctx.cancelled(), "build operation cancelled")
    assert(not os.getenv("WRECKSHOP_VALIDATION_SLOT"), "use the primary lifecycle owner")
    local core = import("tools.pipeline.core.build", {rootdir = ctx.root})
    local e = core.env(ctx)
    if configure then core = configure(ctx, e, core) end
    local output = path.join(e.data, "build", "verification", "lifecycle")
    local manifest = path.join(ctx.root, "tools/pipeline/domains/build/lifecycle-native/Cargo.toml")
    core.cargo(ctx, {"build", "--offline", "--locked", "--manifest-path", manifest,
        "--target", e.target_triple, "--target-dir", output}, {curdir = ctx.root})
    -- Cargo can hard-link its top-level product to the hashed deps image.
    -- Publish one independent private copy per invocation before dispatch.
    local name = "wreckshop-build-helper" .. e.exe_suffix
    local built = path.join(output, e.target_triple, "debug", name)
    local digest = e.files.file_hash(built)
    local binary = path.join(e.temp,name)
    assert(not os.exists(binary) and not os.islink(binary), "build helper destination already in use")
    e.files.publish(built,binary,digest)
    assert(digest == e.files.file_hash(built) and digest == e.files.file_hash(binary), "build helper changed during publication")
    return {env=e,core=core,binary=binary,digest=digest,helper_id=path.filename(e.temp)}
end

function invoke(ctx, tool, action, request)
    assert(not ctx.cancelled or not ctx.cancelled(), "cancelled before " .. action)
    assert(tool.env.files.file_hash(tool.binary) == tool.digest, "native build helper changed")
    request.git = tool.env.git
    if action == "slot" then request.gitSha = tool.env.files.file_hash(request.git) end
    local out, err = tool.env.invoke(tool.env, tool.binary, {action, ctx.root, json.encode(request)}, {curdir = ctx.root})
    if err and #err > 0 then print("%s", err) end
    assert(tool.env.files.file_hash(tool.binary) == tool.digest, "native build helper changed during command")
    return json.decode(out)
end


local function fixture_host(ctx)
    assert(ctx.offline and ctx.host == "windows" and ctx.target == ctx.host and ctx.host_arch == ctx.target_arch,
           "offline native Windows fixture target reader required")
end

local function fixture_file(ctx, file)
    local data_root = path.normalize(path.join(ctx.root, ".data"))
    assert(type(file) == "string" and path.is_absolute(file) and path.normalize(file) == file and
           path.normalize(path.join(data_root, path.relative(file, data_root))) == file,
           "invalid fixture reader artifact path")
    local relative = path.relative(file, data_root):gsub("\\", "/")
    assert(relative ~= "." and not path.is_absolute(relative) and not relative:find("..", 1, true),
           "fixture reader artifact escaped its data root")
    assert(os.isfile(file) and not os.islink(file), "missing or linked fixture reader artifact")
    local directory = path.directory(file)
    while directory and directory ~= data_root do
        assert(os.isdir(directory) and not os.islink(directory), "linked fixture reader artifact ancestor")
        local parent = path.directory(directory)
        assert(parent and #parent < #directory, "invalid fixture reader artifact ancestry")
        directory = parent
    end
    assert(directory == data_root and os.isdir(data_root) and not os.islink(data_root), "invalid fixture reader data root")
end

-- Read-only: callers bind the exact receipt SHA supplied independently by the
-- Build operator. This path does not resolve Cargo or initialize a slot.
function open_fixture_target_reader(ctx, receipt, expected)
    fixture_host(ctx)
    assert(not ctx.cancelled or not ctx.cancelled(), "fixture target reader open cancelled")
    local files = module(ctx, "files")
    fixture_file(ctx, receipt)
    assert(files.file_hash(receipt) == expected, "fixture reader receipt changed")
    local row = json.loadfile(receipt)
    local binary = path.normalize(path.join(path.directory(receipt), "wreckshop-build-helper.exe"))
    assert(row.schemaVersion == 1 and row.kind == "fixture-target" and row.root == ctx.root and
           row.host == ctx.host and row.arch == ctx.host_arch and row.binary == binary and
           type(row.sha256) == "string" and #row.sha256 == 64 and row.sha256:match("^[A-F0-9]+$"),
           "fixture reader receipt does not bind this host and image")
    local function verify_image()
        fixture_file(ctx, receipt)
        fixture_file(ctx, binary)
        assert(files.file_hash(receipt) == expected and files.file_hash(binary) == row.sha256,
               "fixture reader receipt or image changed")
    end
    verify_image()
    return function(linked, target)
        -- A previously issued fixture still needs read-only verification for cleanup.
        fixture_host(ctx)
        verify_image()
        local out, failure
        try {
            function ()
                local build = import("tools.pipeline.domains.build.process", {rootdir=ctx.root, anonymous=true})
                out = build.guarded(ctx.host, function()
                    local text = os.iorunv(binary, {"fixture-target", ctx.root,
                        json.encode({linked=linked,target=target})}, {curdir=ctx.root})
                    return text
                end)
            end,
            catch {function (err) failure = tostring(err) end}
        }
        verify_image()
        if failure then raise("%s", failure) end
        local observed = json.decode(out)
        assert(type(observed) == "table" and observed.schemaVersion == 1 and type(observed.matches) == "boolean",
               "invalid fixture target observation")
        return observed
    end
end

-- The ordinary primary Build owner calls this once per admitted suite.
function prepare_fixture_target_reader(ctx)
    fixture_host(ctx)
    assert(not ctx.cancelled or not ctx.cancelled(), "fixture target reader preparation cancelled")
    assert(not ctx.slot and not ctx.slot_driver and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
           "fixture target reader production needs the primary lifecycle owner")
    local tool = prepare(ctx)
    local receipt = path.normalize(path.join(path.directory(tool.binary), "fixture-target.json"))
    assert(not os.exists(receipt) and not os.islink(receipt), "fixture reader receipt already exists")
    tool.env.files.write_record(receipt, {schemaVersion=1,kind="fixture-target",root=ctx.root,
        host=ctx.host,arch=ctx.host_arch,binary=path.normalize(tool.binary),sha256=tool.digest})
    local digest = tool.env.files.file_hash(receipt)
    return open_fixture_target_reader(ctx, receipt, digest), receipt, digest
end
function cases(ctx, expected, check, configure)
    local selected = {}
    for _, id in ipairs(expected) do selected[id] = true end
    local manifest = import("tools.pipeline.core.registry", {rootdir=ctx.root}).read(ctx.suite_dir)
    assert(#manifest.cases == #expected, "incomplete build case declaration")
    for _, row in ipairs(manifest.cases) do assert(selected[row.id], "undeclared behavior " .. row.id) end
    assert(ctx.scope ~= "suite" or #ctx.cases == #expected, "unexpected complete case count")
    local tool
    return module(ctx, "suite").run(ctx, function(current, row, spec, work)
        assert(selected[row.id] and spec.schema == 1 and spec.id == row.id, "unexpected behavior descriptor")
        if not tool then tool = prepare(ctx, configure) end
        local result = check(tool, row.id, spec, work)
        assert(result.result == "pass" and result.id == row.id, "incorrect native behavior result")
        json.savefile(path.join(work, "observed.json"), result)
        if current.on_case then current.on_case(row) end
        return true
    end)
end
