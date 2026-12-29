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
