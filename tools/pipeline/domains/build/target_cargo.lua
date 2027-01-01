local function inheritance(ctx, f, bindings, spec, dir)
    local variables, original = {}, {}
    for _, group in ipairs({spec.removed, spec.replaced or {}, spec.retained or {}}) do
        for _, name in ipairs(group) do
            original[name], variables[name] = os.getenv(name), "absent-tool"
        end
    end
    local e = bindings.environment(ctx, f, dir, variables)
    for _, name in ipairs(spec.removed) do assert(not e.envs[name], "unexpected inherited variable " .. name) end
    for _, name in ipairs(spec.retained or {}) do assert(e.envs[name] == variables[name], "missing inherited variable " .. name) end
    for _, name in ipairs(spec.replaced or {}) do
        assert(e.envs[name] and e.envs[name] ~= variables[name] and path.is_absolute(e.envs[name]), "missing replacement " .. name)
    end
    for name in pairs(variables) do assert(os.getenv(name) == original[name], "caller setting changed " .. name) end
    return e
end

local function notices(ctx, f, bindings, spec, dir)
    local e = inheritance(ctx, f, bindings, spec, dir)
    local tools = import("tools.pipeline.domains.build.target_tools", {rootdir = ctx.root, anonymous = true})
    local bridge = import("tools.pipeline.domains.build.lifecycle_bridge", {rootdir = ctx.root, anonymous = true})
    local rust = bridge.reference_pin(ctx, "rust")
    assert(type(rust) == "table" and type(rust.Target) == "string" and rust.Target ~= "", "missing notices Rust target pin")
    local control, caller = tools.toolchain(f, e.files, dir), bindings.boundary(ctx, f, dir)
    local rustdoc = control.envs.RUSTDOC
    control.envs, control.cargo_home = e.envs, e.cargo_home
    control.envs.RUSTDOC = rustdoc
    local seen = {}
    control.invoke = function(current, program, args)
        assert(program == current.cargo and current.envs.CARGO_HOME == e.cargo_home, "wrong notices tool or home")
        for _, name in ipairs(spec.removed) do assert(not current.envs[name], "notices inherited " .. name) end
        table.insert(seen, table.copy(args))
        return "", ""
    end
    local source = io.readfile(path.join(ctx.root, "tools/pipeline/domains/build/notices.lua"))
    f.put(dir, "notice_fixture.lua", source .. "\nfunction fixture(...) return compare(...) end\n")
    local module = import("notice_fixture", {rootdir = dir, anonymous = true, nocache = true})
    local native = {
        reference_pin = function(current, name)
            assert(current == ctx and name == "rust", "wrong notices reference pin")
            return rust
        end,
        invoke = function(current, tool, command, request)
            assert(current == ctx and command == "notices")
            if request.id == "cache" then assert(request.home == e.cargo_home)
            else assert(request.id == "rust-list" and os.isfile(request.metadata) and os.isfile(request.tree)) end
        end
    }
    local proxy = {env = e, core = {cargo = function(current, args, options)
        assert(current == ctx and options.curdir == ctx.root, "wrong notices workspace")
        return caller.invoke(current, control, args)
    end}}
    module.fixture(ctx, native, proxy, {}, "rust-list", dir)
    assert(#seen == 2, "expected metadata and tree")
    for index, args in ipairs(spec.commands) do
        local actual = seen[index]
        assert(actual[1] == args[1], "unexpected notices Cargo operation")
        local flags, targets = {}, 0
        for i, argument in ipairs(actual) do
            assert(argument:sub(1, 9) ~= "--target=", "unexpected notices Cargo target syntax")
            flags[argument] = true
            if argument == "--target" then
                assert(actual[1] == "tree" and actual[i+1] == rust.Target, "wrong notices Cargo target")
                targets = targets + 1
            end
        end
        assert(targets == (actual[1] == "tree" and 1 or 0), "unexpected notices target count")
        for _, argument in ipairs({args[2], "--locked", "--offline"}) do
            assert(flags[argument], "missing notices argument " .. argument)
        end
    end
end

-- The copied workspace permits a single metadata command. Neither the full
-- build nor another case can use that manifest or its scratch directories.
local function metadata_arguments(ctx, f, spec, dir, caller)
    local modules = {rootdir=ctx.root,anonymous=true}
    local files = import("tools.pipeline.domains.build.files",modules)
    local policy = import("tools.pipeline.domains.build.slot_metadata",modules)
    assert(spec.metadataCase == "member-renamed","missing metadata case")
    local id,run = spec.metadataCase,"fixture"
    local base = path.join(dir,"selected")
    local work = path.join(base,"testing/workspace/discovery",run,"discovery")
    files.directory(path.join(work,id))
    local src = policy.case_source(path.join(work,id),id)
    local manifest = f.put(src,"Cargo.toml","[workspace]")
    f.put(src,"Cargo.lock")
    local home,target = path.join(src,".data/cargo"),path.join(src,".data/target")
    files.directory(home)
    local row = {id=id,file="cases/"..id..".lua"}
    local cancelled = false
    local child = {root=ctx.root,command="layout",name="discovery",scope="suite",slot_driver={isolated=true,task="ws-slot"},
        run_id=run,slot="fixture",job="layout",work_dir=work,data_root=base,cases={row},
        cancelled=function() return cancelled or ctx.cancelled() end}
    local complete = policy.bind(child,run)
    local e = {root=ctx.root,data=base,command="layout",slot=child.slot,slot_driver=child.slot_driver,files=files,
        output=path.join(base,"build"),cargo_home=home,envs={WRECKSHOP_VALIDATION_JOB=child.job,CARGO_NET_OFFLINE="true",CARGO_HOME=home}}
    local args = {"metadata","--no-deps","--offline","--format-version","1","--manifest-path",manifest}
    local options = {envs={CARGO_TARGET_DIR=target}}
    local output,finish = caller.arguments(e,args,options)
    assert(output == target and args[7] == manifest,"selected workspace changed")
    finish()
    local function refused(reason) f.refuse(function() caller.arguments(e,args,options) end,reason) end
    args[1] = "build"
    refused("unexpected validation manifest")
    args[1],args[7] = "metadata",path.join(policy.case_source(path.join(work,"positive-control"),"positive-control"),"Cargo.toml")
    refused("selected metadata arguments")
    args[7],options.envs.CARGO_TARGET_DIR = manifest,path.join(base,"build")
    refused("private Cargo paths")
    options.envs.CARGO_TARGET_DIR,cancelled = target,true
    refused("inactive layout")
    cancelled = false
    f.put(src,"Cargo.toml","[workspace]\nmembers=[]")
    f.refuse(finish,"altered selected metadata")
    f.put(src,"Cargo.toml","[workspace]")
    child.on_case({suite=child.name,run=run,id=id,file=row.file,result="pass"})
    complete()
    refused("active layout case")
end

local function arguments(ctx, f, spec, dir)
    local caller = import("tools.pipeline.domains.build.cargo", {rootdir = ctx.root, anonymous = true})
    local e = {root = dir, output = path.join(dir, ".data/build")}
    if spec.arguments then
        assert(caller.arguments(e, spec.arguments, {}) == e.output, "unexpected output redirect")
        assert(table.concat(spec.arguments, "\n") == table.concat(spec.expected, "\n"), "arguments changed")
        metadata_arguments(ctx,f,spec,dir,caller)
        return
    end
    for _, command in ipairs(spec.commands) do
        assert(caller.arguments(e, command, {}) == e.output)
        for _, option in ipairs(spec.options) do
            local argv = {}
            for _, arg in ipairs(command) do table.insert(argv, arg) end
            for _, arg in ipairs(option) do table.insert(argv, arg) end
            assert(option[1]:sub(1, #spec.reason) == spec.reason)
            f.refuse(function() caller.arguments(e, argv, {}) end, "forbidden Cargo override", spec.reason)
            if spec.reason == "--%" then
                -- This option alone must also be rejected, independently of --config.
                local isolated = {}
                for _, arg in ipairs(command) do table.insert(isolated, arg) end
                table.insert(isolated, spec.reason)
                f.refuse(function() caller.arguments(e, isolated, {}) end, "forbidden Cargo override", spec.reason)
            end
        end
    end
end

local function lookup(ctx, f, bindings, spec, dir)
    local platform = import("tools.pipeline.core.platform", {rootdir = ctx.root, anonymous = true})
    local suffix = platform.resolve(ctx.root, ctx.host, ctx.target, ctx.host_arch, ctx.target_arch).host_exe_suffix
    local name, original = spec.command .. suffix, path.join(dir, "original")
    local function fixture(search)
        return bindings.environment(ctx, f, dir, {PATH = search})
    end
    if spec.search then
        f.refuse(function() fixture(table.concat(spec.search, path.envsep())) end, "Git", "git")
        return
    end
    local program = f.put(original, name)
    local e = fixture(original)
    assert(e.git == program, "fixture Git was not selected")
    if spec.siblings then
        for _, sibling in ipairs(spec.siblings) do
            local leaf = sibling:find(".", 1, true) and sibling or sibling .. suffix
            local planted = f.put(original, leaf)
            f.refuse(function() fixture(original) end, leaf)
            os.mv(planted, path.join(dir, leaf .. ".saved"))
        end
        return
    end
    local locations = {shims = e.bin, rust = path.directory(e.rustc), zig = e.paths.zig, node = e.paths.node}
    local planted, observed = {}, {}
    for _, key in ipairs(spec.paths) do
        local file = f.put(assert(locations[key], "missing fixture tool folder " .. key), name)
        planted[file] = true
    end
    for _, folder in ipairs(path.splitenv(e.envs.PATH)) do
        local candidate = path.join(folder, name)
        if os.isfile(candidate) then
            table.insert(observed, candidate)
            planted[candidate] = nil
        end
    end
    assert(table.empty(planted), "a planted Git was never in the search")
    if spec.expected == "first" then assert(observed[1] == program, "another tool directory supplies Git before the selected one")
    else assert(e.git == program and os.isfile(e.git), "wrong direct Git program") end
end

local function module_paths(ctx, f, spec, dir)
    local other = path.join(dir, spec.outside)
    for _, module in ipairs(spec.names) do
        local name = "tools.pipeline." .. module
        local file = name:gsub("%.", "/") .. ".lua"
        f.put(other, file, "function fixture_marker() return true end\n")
        local shadow = import(name, {rootdir = other, anonymous = true, nocache = true})
        assert(shadow.fixture_marker() == true)
        local actual = import(name, {rootdir = ctx.root, anonymous = true, nocache = true})
        local member = module == "core.build" and "env" or "read"
        assert(not actual.fixture_marker and type(actual[member]) == "function", "module replaced " .. name)
    end
end

local function archive(ctx, f, bindings, spec, dir)
    local planted = path.join(dir, "planted")
    local trace = path.join(dir, "trace.txt")
    f.put(planted, ".curlrc", 'trace-ascii = "' .. trace:gsub("\\", "/") .. '"\n')
    local variables = {}
    for _, name in ipairs(spec.outside) do variables[name] = planted end
    local e = bindings.environment(ctx, f, dir, variables)
    assert(not e.envs.CURL_HOME and os.isfile(e.tar) and os.isfile(e.curl), "archive tools depend on outside settings")
    e.binding.archive_host(e,planted)
    local installation = import("tools.pipeline.domains.build.installation", {rootdir = ctx.root, anonymous = true})
    local input = f.put(dir, "files/" .. spec.filename)
    local cached = path.join(e.downloads, spec.archive)
    e.invoke(e, e.tar, {"-cf", cached, "-C", path.directory(input), spec.filename})
    local pin = {Url = "https://example.invalid/" .. spec.archive, Hash = e.files.file_hash(cached), Strip = 0}
    e.packages = {tool = pin}
    for index, probe in ipairs(spec.probes) do
        pin.Probe = probe
        e.paths.tool = path.join(e.data, "out[" .. index .. "]")
        installation.verify(e, true, {tool = true})
        f.equal(e.files.entries(e.paths.tool), {".record", spec.filename})
    end
    -- Intercept curl at its process boundary. This case never makes a request.
    local attempted = false
    e.invoke = function(current, program, args)
        assert(program == current.curl and args[1] == "--disable", "curl settings are enabled")
        attempted = true
        raise("fixture download rejected")
    end
    e.fetch, pin.Url, e.paths.tool = true, "https://example.invalid/other.tar", path.join(e.data, "missing")
    f.refuse(function() installation.verify(e, true, {tool = true}) end, "fixture download rejected")
    assert(attempted and not os.exists(trace), "curl read outside settings")
end

function check(ctx, row, spec, dir)
    local opts = {rootdir = ctx.root, anonymous = true}
    local f = import("tools.pipeline.domains.build.target_fixtures", opts)
    local bindings = import("tools.pipeline.domains.build.target_bindings", opts)
    if spec.action or spec.folders then
        local policy = import("tools.pipeline.domains.build.target_policy", opts)
        local checkout = import("tools.pipeline.domains.build.target_checkout", opts)
        checkout.check(ctx, f, bindings.environment(ctx, f, dir, {}), policy, dir, spec)
    elseif spec.command then lookup(ctx, f, bindings, spec, dir)
    elseif spec.options or spec.arguments then arguments(ctx, f, spec, dir)
    elseif spec.commands then notices(ctx, f, bindings, spec, dir)
    elseif spec.removed then inheritance(ctx, f, bindings, spec, dir)
    elseif spec.names then module_paths(ctx, f, spec, dir)
    elseif spec.archive then archive(ctx, f, bindings, spec, dir)
    elseif spec.flags then bindings.managed(ctx, f, spec, dir)
    else raise("unrecognized Cargo case %s", row.id) end
    return true
end
