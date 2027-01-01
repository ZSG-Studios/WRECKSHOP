-- Private API used by registered native suites. Only named routes can accept command inputs.
local function load_module(ctx,name)
    return import("tools.pipeline." .. name, {rootdir=ctx.root,anonymous=true})
end

function env(ctx)
    if ctx.slot_driver and ctx.slot_driver.metadata_directory then
        ctx.slot_driver.metadata_directory()
    end
    return load_module(ctx,"domains.build.environment").resolve(ctx)
end

-- The real checkout and each copied discovery workspace have different read
-- roots. Only the current case owns the scratch Cargo directories in a slot.
function metadata_env(ctx,dir)
    assert(ctx.offline and ctx.cancelled and not ctx.cancelled(),"inactive metadata request")
    local outputs = dir
    if ctx.slot then
        assert(ctx.command == "layout" and ctx.slot_driver and ctx.slot_driver.metadata_directory,
               "metadata needs the active layout driver")
        outputs = ctx.slot_driver.metadata_directory(dir)
    end
    local e = load_module(ctx,"domains.build.environment").resolve(ctx)
    e.cargo_home = path.join(outputs,".data/cargo")
    e.files.directory(e.cargo_home)
    e.envs.CARGO_HOME = e.cargo_home
    return e,path.join(outputs,".data/target")
end

function cargo(ctx,argv,opt)
    return load_module(ctx,"domains.build.cargo").invoke(ctx,env(ctx),argv,opt)
end

-- A reviewed live provider supplies its own expected identity. Build checks
-- the produced image, receipt, source inputs and sibling before handoff.
function private_role(ctx,e,program,expected)
    assert(type(expected) == "string" and #expected == 64 and expected:match("^[0-9A-F]+$"),"expected reviewed helper SHA-256")
    return load_module(ctx,"domains.build.private_files").role(ctx,e,program,expected)
end

function compact_roles(ctx,e,sha)
    return load_module(ctx,"domains.build.compact").roles(ctx,e,sha)
end

local function flags(ctx)
    local map = {["linker"]="Linker",["linker-sha256"]="LinkerSha256",fetch="Fetch",
                 language="language",steam="steam",rebuild="rebuild",label="label",keep="keep"}
    ctx.inputs = ctx.inputs or {}
    for i,value in ipairs(ctx.args or {}) do
        local key,argument = value:match("^%-%-([%w%-]+)=(.+)$")
        if value:sub(1,2) == "--" then
            local field = assert(map[key or value:sub(3)],"unexpected build flag")
            assert(ctx.inputs[field] == nil,"duplicate build option " .. field)
            ctx.inputs[field] = argument or true
        else
            assert(i == 1 and not ctx.subject, "unexpected build subject")
            ctx.subject = value
        end
    end
    if ctx.inputs.keep then
        local n = tonumber(ctx.inputs.keep)
        assert(n and n >= 1 and n == math.floor(n),"expected positive run retention")
        ctx.inputs.keep = n
    end
    if ctx.inputs.steam then
        assert(ctx.inputs.steam == true and (ctx.command == "build" or ctx.command == "test"),"unsupported Steam command")
    end
    assert(not (ctx.offline and ctx.inputs.Fetch),"offline mode forbids fetch")
    if ctx.inputs.Fetch ~= true then ctx.offline = true end
    ctx.cancelled = ctx.cancelled or function () return false end
end

-- Only core.slot constructs this context after checking the active log, ticket,
-- registration, scope, platform, and owner. Public run() is always primary-only.
function run_slot(ctx)
    local driver = ctx.slot_driver
    assert(driver and driver.isolated == true and driver.task == "ws-slot" and ctx.slot and ctx.job
        and ctx.data_root and ctx.cancelled and not ctx.cancelled(), "inactive or invalid validation driver")
    assert(os.getenv("WRECKSHOP_VALIDATION_SLOT") == ctx.slot and os.getenv("WRECKSHOP_VALIDATION_JOB") == ctx.job and
        os.getenv("WRECKSHOP_VALIDATION_DATA") == ctx.data_root, "wrong validation consumer environment")
    flags(ctx)
    assert(ctx.offline == true and not ctx.inputs.Fetch, "validation consumer requires local inputs")
    local lifecycle = load_module(ctx,"domains.build.lifecycle")
    local result = lifecycle.run_slot(ctx)
    assert(not ctx.cancelled(), "validation slot changed during use")
    return result
end

local function suite(ctx,selector)
    local registry = load_module(ctx,"core.registry")
    local runner = load_module(ctx,"core.runner")
    local plans = registry.select_cases(registry.discover(ctx.root,true),{selector})
    local options = table.copy(ctx)
    options.inputs = {[plans[1].name]=table.copy(ctx.inputs)}
    options.inputs[plans[1].name].label,options.inputs[plans[1].name].keep = nil,nil
    options.work_dir,options.route = runner.workspace(ctx.root),ctx.command
    return runner.execute(options,plans)
end

function run(ctx)
    assert(not ctx.slot and not ctx.data_root and not os.getenv("WRECKSHOP_VALIDATION_SLOT"), "use the isolated slot driver")
    flags(ctx)
    local command = ctx.command
    local function domain(name)
        return load_module(ctx,"domains.build." .. name)
    end
    assert(not ctx.bootstrap_root, "Cold bootstrap root is allocated by setup")
    assert(ctx.inputs.ColdBootstrap == nil or command == "setup", "ColdBootstrap is a setup option")
    if command == "list" then return domain("workspace").list(ctx) end
    local platform = load_module(ctx,"core.platform").resolve(ctx.root,ctx.host,ctx.target,ctx.host_arch,ctx.target_arch)
    assert(platform.can_execute, "requested build target has no native compiler on this host")
    ctx.host,ctx.host_arch,ctx.target,ctx.target_arch = platform.host,platform.host_arch,platform.target,platform.target_arch
    local aliases = {target="build-target",abi="native-abi",world="native-world",startup="launch-startup",
        ["check-rust-worker"]="build-linux-cpu/check-rust-worker",["startup-blank"]="build-linux-cpu/startup-blank"}
    if aliases[command] then return suite(ctx,aliases[command]) end
    if command == "setup" or command == "doctor" then
        local installation = domain("installation")
        installation.preflight(ctx)
        if ctx.inputs.ColdBootstrap ~= nil then
            ctx.bootstrap_root = installation.cold_root(ctx,domain("files"))
        end
        return installation.run(ctx,env(ctx))
    end
    if command == "validation-lifecycle" or command == "init-slot" or command == "recover-slot" or
       command == "complete-slot" or command == "slot-consumer" then return domain("lifecycle").run(ctx) end
    if command == "consumers" or command == "consumers-built" then return domain("consumers").run(ctx) end
    if command == "website" or command == "notices" then return domain(command).run(ctx) end
    if command == "stale" then
        assert(not ctx.subject,"stale takes no subject")
        local state = domain("history").run(ctx)
        local subjects = {}
        for subject in pairs(state) do table.insert(subjects,subject) end
        table.sort(subjects)
        for _,subject in ipairs(subjects) do print("%s  %s",subject,state[subject]) end
        return state
    end
    if command == "upstream-check" then return domain("upstream").check(ctx,env) end
    local e = env(ctx)
    if command == "role-graph" then return domain("cpu").graph(ctx,e,e.files.unique(path.join(e.data,"validation/role-graph"))) end
    if command == "upstream" then return domain("upstream").run(ctx,e) end
    if command == "build-compact-dev" then return domain("compact").run(ctx,e) end
    if command == "build-client" or command == "build-server" or command == "build-worker" or
       command == "build-incompatible-client" or command:match("^build%-trial%-") or command == "prepare-csharp" then
        return domain("roles").run(ctx,e)
    end
    if command == "build" or command == "test" or command == "test-server" or
       command == "test-world" or command == "test-worker" then
        if command == "test-worker" or command == "test-world" or
           (command == "test-server" and not ctx.subject and e.explicit_target) then
            -- Capture backend selections before invoking Cargo. The receipt cannot choose them.
            ctx.package_target = {triple=e.target_triple,output=e.output}
        end
        return domain("workspace").run(ctx,e)
    end
    if command == "addons" or command == "check" or command == "check-addon" or command == "package" then
        return domain("guests").run(ctx,e)
    end
    raise("Unknown build command %s",command)
end
