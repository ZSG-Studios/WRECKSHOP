local pcall = import("lib.lua.pcall",{anonymous=true})
-- Desktop and standalone roles run only the workspace's reviewed commands.
local function pin(file, name)
    assert(os.isfile(file) and not os.islink(file) and os.filesize(file) > 0, "Missing built " .. name)
    return {name=name, sha256=hash.sha256(file)}
end

local function role(ctx, env, flags, subject)
    local client = ctx.command == "play-client"
    local name = client and "client" or "server"
    local root = path.join(env.role_root,name)
    assert(not os.islink(env.role_root) and not os.islink(root), "Linked role output")
    local program = path.join(root,"wreckshop" .. env.suffix)
    local images = {[program]=pin(program,name)}
    local manifest = ctx.launch_record
    local opts = {rootdir=ctx.root,anonymous=true}
    local build = import("tools.pipeline.core.build",opts)
    local helper = assert(manifest.privateHelper, "Missing published role helper")
    manifest.program = images[program]
    if not client then
        local worker = path.join(root,"wreckshop-worker" .. env.suffix)
        images[worker] = pin(worker,"worker")
        manifest.worker = images[worker]
    end
    local function verify()
        for file, identity in pairs(images) do
            assert(pin(file,identity.name).sha256 == identity.sha256, "Role changed during launch")
        end
        local checked = build.private_role(ctx,env,program,helper.sha256)
        assert(checked.receiptSha256 == helper.receiptSha256 and
               env.envs.WRECKSHOP_PRIVATE_HELPER_SHA256 == checked.sha256, "Published role helper changed")
    end
    local session = path.absolute(client and flags["connection-file"] or flags["session-dir"],ctx.root)
    local address = client and flags["server-address"] or flags.bind
    return {argv={program,client and "--join" or "--host",subject,address,session},
            logs_only=true, verify=verify, name=name}
end

local function desktop(ctx, env, flags, subject)
    local args = {env.cargo, "run","--locked","-p","wreckshop"}
    if env.explicit_target then table.insert(args,"--target"); table.insert(args,env.target_triple) end
    if ctx.offline then table.insert(args,"--offline") end
    if env.slot then
        assert(ctx.command == "catalog" and ctx.offline and flags.offline and not flags.steam and
               subject == ctx.subject, "Unexpected isolated catalog arguments")
        table.insert(args,"--target-dir")
        table.insert(args,env.output)
    end
    if flags.steam then table.insert(args,"--features"); table.insert(args,"steam") end
    if ctx.command == "catalog" then
        table.insert(args,"--")
        table.insert(args,"--catalog")
        if subject then table.insert(args,subject) end
    end
    return {argv=args, name=ctx.command, logs_only=ctx.command ~= "catalog"}
end

local function staged_catalog(ctx, env, flags, subject)
    local role = flags.role
    local reviewed = flags["review-input-sha256"]
    assert(ctx.host == "windows" and ctx.host_arch == "x86_64" and not env.slot and not flags.steam and
           (role == "server" or role == "client") and subject and type(reviewed) == "string" and
           #reviewed == 64 and reviewed:match("^%x+$"), "Expected a reviewed Windows movement stage and one catalog role")
    local manifest = path.absolute(subject,ctx.root)
    local opts = {rootdir=ctx.root,anonymous=true}
    local public = import("tools.pipeline.domains.launch.public",opts)
    local pins = import("tools.pipeline.domains.launch.pins",opts)
    local staging = import("tools.pipeline.domains.launch.stage",opts)
    local images,relative = public.images(env),{}
    for name,image in pairs(images) do relative[name] = path.relative(image,ctx.root):gsub("\\","/") end
    local function verify()
        local stage = pins.verify_stage(ctx.root,manifest,relative,public.stage_target(env))
        assert(stage.ManifestSha256 == reviewed:upper(), "Movement stage differs from its independent pin")
        local helper = staging.package_identity(ctx,env,images,assert(stage.PrivateHelper,"missing staged helper identity"))
        return stage,helper
    end
    local stage,helper = verify()
    ctx.launch_record.program = {name=role,sha256=stage.ArtifactSha256[role]}
    ctx.launch_record.privateHelper = helper
    ctx.launch_record.stageSha256 = stage.ManifestSha256
    return {argv={images[role],"--catalog","movement"}, name=role .. "-catalog",
        verify=verify, timeout_ms=60000, staged_catalog=true}
end

local function catalog(ctx,env,text,subject)
    assert(text:find("%S"),"Catalog returned no output")
    if env.slot then
        local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
        local inventory = data.read(path.join(ctx.root,"tools/tests/expected.json")).Catalog
        assert(data.is_array(inventory) and #inventory == 10,"Incomplete catalog inventory")
        local expected = table.concat(inventory,"\n")
        if subject then
            local known = subject == "blank"
            for _, id in ipairs(inventory) do if id == subject then known = true end end
            assert(known and subject:match("^[a-z0-9%-]+$"),"Unknown catalog subject")
            local spec = data.read(path.join(ctx.root,"tools/tests/suites/launch-startup/cases/catalog-" .. subject .. ".json"))
            assert(spec.id == "catalog-" .. subject and spec.kind == "catalog" and spec.item == subject and
                   type(spec.line) == "string" and spec.line:find("%S"), "Missing selected catalog expectation")
            expected = spec.line
        end
        assert(text:gsub("\r\n","\n") == expected .. "\n","Isolated catalog output differs")
        ctx.launch_record.catalogSha256 = env.files.digest(text)
    end
    print("%s",(text:gsub("\r?\n$","")))
end

-- A failed role process keeps the fixed launcher reason and a fixed code, never its error.
function run_role(ctx,process,request)
    local ok, row = pcall(process.run,ctx,request)
    if ok then return row end
    ctx.launch_record.failureCode = import("reason",{rootdir=os.scriptdir(),anonymous=true}).code(ctx.launch_failure or row)
    return nil, ctx.launch_failure or (ctx.command .. " failed during " .. ctx.launch_record.phase)
end

function run(ctx, flags, subject)
    for name in pairs(ctx.inputs) do
        assert(name == "Linker" or name == "LinkerSha256" or name == "Git" or name == "SDKROOT",
               "Unexpected standalone launch input")
    end
    local process = import("tools.pipeline.domains.launch.process",{rootdir=ctx.root,anonymous=true})
    local env = process.environment(ctx)
    local desktop_command = ctx.command == "run" or ctx.command == "catalog"
    local staged = ctx.command == "catalog" and (flags.role or flags["review-input-sha256"])
    local request = (staged and staged_catalog or desktop_command and desktop or role)(ctx,env,flags,subject)
    request.cwd = ctx.root
    request.dir = path.join(ctx.work_dir,request.name)
    request.timeout_ms = request.timeout_ms or 86400000
    local row, first = run_role(ctx,process,request)
    if request.verify and not pcall(request.verify) then
        first = first and first .. "; role image changed or unavailable" or "Role image changed or unavailable"
    end
    if first then ctx.launch_failure = first; raise("%s",first) end
    ctx.launch_record.phase = "verify-terminal"
    if request.staged_catalog then
        local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
        local spec = data.read(path.join(ctx.root,"tools/tests/suites/launch-startup/cases/catalog-movement.json"))
        assert(row.code == 0 and not row.stderr:find("%S") and spec.id == "catalog-movement" and
               spec.kind == "catalog" and spec.item == "movement" and type(spec.line) == "string" and
               row.stdout:trim() == spec.line, "Reviewed movement catalog output differs")
        ctx.launch_record.catalogSha256 = env.files.digest(row.stdout)
        print("%s",spec.line)
    elseif ctx.command == "catalog" then
        catalog(ctx,env,row.stdout,subject)
    end
    return true
end
