-- Each child owns its project, caches and captures. Only fixture copies are edited.
local here = path.join(os.scriptdir(), "../../..")
local f = import("fixture", {rootdir=os.scriptdir(), anonymous=true})
local build = import("core.build", {rootdir=here, anonymous=true})
local data = import("core.data", {rootdir=here, anonymous=true})

local function prepare_timeout(ctx, e)
    -- Environment resolution can take time. Check again before creating the first case output.
    if ctx.slot then
        local lease = import("domains.backlog.timeout_lease", {rootdir=here, anonymous=true})
        local id, _, check = lease.open({root=ctx.root, name="native-guests", work_dir=e.root,
                                         cancelled=ctx.cancelled, backlog_env=e})
        assert(id.job == ctx.job and id.run == ctx.run_id, "Wrong timeout setup owner")
        check()
    else
        local timeout = import("domains.backlog.guest_timeout", {rootdir=here, anonymous=true})
        e.invoke = timeout.ordinary(ctx, e)
    end
    assert(ctx.cancelled() == false, "Timeout setup cancelled")
    local dir = e.root
    while #dir > 0 do
        local checked = dir:match("^%a:$") and dir .. "/" or dir
        assert(os.isdir(checked) and not os.islink(checked), "Missing or linked timeout setup directory")
        local parent = path.directory(dir)
        if checked ~= dir or not parent or #parent == 0 or #parent >= #dir then break end
        dir = parent
    end
    local private = path.join(e.root, ".data")
    assert(not os.exists(private) and not os.islink(private), "Reused timeout setup directory")
end

function environment(ctx, dir)
    local e = build.env(f.request(ctx))
    if ctx.slot then
        local suffix = path.relative(dir, ctx.work_dir):gsub("\\", "/")
        assert(e.slot == ctx.slot and e.data == ctx.data_root and not path.is_absolute(suffix)
               and not suffix:find("..",1,true) and not os.islink(dir), "Invalid selected fixture root")
        e.envs.WRECKSHOP_VALIDATION_STEP = assert(os.getenv("WRECKSHOP_VALIDATION_STEP"))
    end
    e.root, e.temp = dir, path.join(dir, ".data/tmp")
    if ctx.work_dir and dir == path.join(ctx.work_dir, "guest-timeout") then prepare_timeout(ctx, e) end
    os.mkdir(e.temp)
    e.envs.TEMP, e.envs.TMP, e.envs.TMPDIR = e.temp, e.temp, e.temp
    e.envs.XMAKE_GLOBALDIR = path.join(dir, ".data/global")
    e.envs.XMAKE_CONFIGDIR = path.join(dir, ".data/config")
    e.envs.XMAKE_PROGRAM_DIR = os.programdir()
    return e
end

function checkout(ctx, work, suite, guest)
    local inputs = {"xmake.lua", "tools/pipeline/core", "tools/pipeline/backends", "tools/pipeline/domains/build",
        "tools/tests/expected.json", "tools/tests/register.json", "tools/tests/server-groups.json"}
    if suite then
        local prefix = "tools/tests/suites/" .. suite .. "/"
        f.append(inputs, {prefix .. "suite.json", prefix .. "run.lua"})
        for _, row in ipairs(data.read(path.join(ctx.root, prefix, "suite.json")).cases) do
            table.insert(inputs, prefix .. row.file)
        end
    end
    if suite == "launch-startup" then
        -- The ordinary nested selection captures the helper's Cargo config
        -- before it reaches the deliberately refusing toolchain.
        local cargo_dir = path.join(ctx.root, ".cargo")
        local config = path.join(cargo_dir, "config.toml")
        assert(os.isdir(cargo_dir) and not os.islink(cargo_dir) and
               os.isfile(config) and not os.islink(config), "missing or linked input " .. config)
        f.append(inputs, {"Cargo.toml", "Cargo.lock", ".cargo/config.toml",
                          "tools/pipeline/domains/launch", "experiences/blank", "game/runtime/startup.rs"})
    elseif suite then
        table.insert(inputs, "tools/pipeline/domains/backlog")
        if suite == "native-world" then
            -- World snapshots the workspace manifests before it resolves the refused toolchain.
            local pack_manifest = "tools/addons/dotnet/pack/Cargo.toml"
            local manifest = path.join(ctx.root, pack_manifest)
            assert(os.isfile(manifest) and not os.islink(manifest), "missing or linked input " .. manifest)
            f.append(inputs, {"Cargo.toml", "Cargo.lock", ".cargo", "game/Cargo.toml",
                              "game/runtime/addon-worker/Cargo.toml", pack_manifest, "game/shared/world"})
        end
    else
        f.append(inputs, {"addons", "experiences", "tools/pipeline/domains/backlog", "tools/tests/suites/native-guests",
                          "tools/pipeline/domains/verification/discovery",
                          "Cargo.toml", "Cargo.lock", ".cargo"})
    end
    if not ctx.slot and (guest or suite == "native-abi") then
        local sources = import("core.verification_sources",{rootdir=here,anonymous=true})
        local suite_root = suite and "tools/tests/suites/" .. suite
        for _, name in ipairs(sources.guest_inputs()) do
            local covered = name == suite_root
            for _, parent in ipairs(inputs) do
                covered = covered or parent == name or name:sub(1, #parent + 1) == parent .. "/"
            end
            if not covered then table.insert(inputs, name) end
        end
    end
    local dir = f.checkout(ctx, work, inputs)
    if suite == "launch-startup" then
        local config = ".cargo/config.toml"
        local copied = path.join(dir, config)
        assert(os.isfile(copied) and not os.islink(copied) and
               hash.sha256(copied) == hash.sha256(path.join(ctx.root, config)),
               "isolated startup Cargo config differs")
    end
    return dir
end

function selectors(dir, package_fixture)
    -- Keep the real ws parser and Build guest selector. This fixture cannot build,
    -- take a run claim, or satisfy rejection with a missing SDK or Unix linker.
    local build_dir = path.join(dir, "tools/pipeline/domains/build")
    assert(os.isfile(path.join(build_dir, "guests.lua")), "missing portable Build guest selector")
    local stub = [[function resolve(ctx)
    assert(ctx.offline and (ctx.command == "addons" or ctx.command == "check-addon"), "unexpected fixture command")
    return {root=ctx.root}
end
]]
    if package_fixture then
        stub = stub:gsub('ctx.command == "check%-addon"', 'ctx.command == "check-addon" or ctx.command == "package"')
    end
    f.write(path.join(build_dir, "environment.lua"), stub)
    f.write(path.join(build_dir, "proof.lua"), 'function claim() raise("unexpected run claim") end\n')
end

function unknown(ctx, dir, id, extra, verb)
    local status, log = command(ctx, dir, {verb or "check-addon", id})
    local expected = extra and "inventory: unexpected package " .. id .. " at " or "unknown addon " .. id
    assert(status ~= 0 and log:find(expected, 1, true), "wrong addon refusal: " .. log)
    assert(#os.files(path.join(dir, ".data/**/result.json")) == 0, "a refused addon created a run")
end

function command(ctx, root, args, cwd)
    assert(not ctx.cancelled(), "cancelled before child command")
    local e = environment(ctx, root)
    local out = path.join(e.temp, hash.uuid4())
    local status, err
    local argv = {ctx.slot and "ws-slot-fixture" or "ws", "-P", root, "--offline"}
    f.append(argv, args)
    try {
        function()
            e.invoke(e, os.programfile(), argv, {curdir=cwd or root, stdout=out, stderr=out .. ".err",
                timeout=60000, exited=function(code) status=code end})
        end,
        catch {function(reason) err = tostring(reason) end}
    }
    assert(status ~= nil and not ctx.cancelled(), err or "no child exit status")
    local log = io.readfile(out) .. "\n" .. io.readfile(out .. ".err")
    assert((status ~= 0) == (err ~= nil), err or log)
    return status, log
end

function refused(ctx, work, route, suite, expected, subject)
    local dir = checkout(ctx, work, suite)
    local manifest = data.read(path.join(dir, "tools/tests/suites", suite, "suite.json"))
    assert(manifest.name == suite and #manifest.cases == expected, "wrong refusal inventory")
    -- All three producers resolve the same Build environment. Refuse only that
    -- acquisition, leaving the real coordinator, admission and receipt code intact.
    local provider = "tools/pipeline/domains/build/environment.lua"
    f.write(path.join(dir, provider), [[function resolve(ctx)
    assert(ctx.offline == true and ctx.cancelled() == false and ctx.run_id, "invalid refusal context")
    raise("toolchain refused %s/%s run %s", ctx.name, ctx.scope, ctx.run_id)
end
]])
    local previous = {}
    local function attempt(args, focused, preflight)
        local status, log = command(ctx, dir, args)
        local file
        for _, name in ipairs(os.files(path.join(dir, ".data/validation/verification/*/result.json"))) do
            if not previous[name] then
                assert(not file, "multiple new refusal receipts")
                file, previous[name] = name, true
            end
        end
        assert(file and status ~= 0, "missing failed verification receipt: " .. log)
        local batch = path.directory(file)
        local receipt = data.read(file)
        local entry, scope = receipt.selections[1], focused and "case" or "suite"
        local reason = preflight or ("toolchain refused " .. suite .. "/" .. scope .. " run " .. receipt.run)
        assert(log:find(reason, 1, true), "wrong refusal: " .. log)
        assert(receipt.route == (focused and "test-case" or route) and receipt.result == "fail" and
               receipt.offline == true and receipt.diagnostic == false and #receipt.selections == 1 and
               receipt.run == path.filename(batch) and entry.run == receipt.run and entry.selection == 1 and
               entry.work == "1-" .. suite and entry.result == "fail" and entry.suite == suite and entry.scope == scope and
               #entry.requested == (focused and 1 or expected) and #entry.observed == 0 and #entry.completed == 0,
               "incorrect refusal attribution")
        for i, id in ipairs(entry.requested) do
            assert(id == (focused or manifest.cases[i].id), "wrong requested refusal case " .. id)
        end
        local pinned = false
        for _, source in ipairs(entry.sources) do
            if source.path == provider then
                assert(not pinned and source.sha256 == hash.sha256(path.join(dir, provider)):upper(), "wrong refusal provider")
                pinned = true
            end
        end
        assert(pinned, "refusal provider missing from source pins")
        return path.join(batch, entry.work), receipt.run, reason
    end
    if route == "startup" then
        local blank = data.read(path.join(dir, "tools/tests/suites", suite, "cases/blank.json"))
        assert(blank.id == "blank" and blank.experience == "blank" and manifest.cases[1].id == blank.id and
               subject == "experiences/" .. blank.experience .. "/startup", "wrong startup subject")
        local binding = import("launch", {rootdir=path.join(dir, "tools/pipeline/backends", ctx.host), anonymous=true})
        local id, gate = blank.id, nil
        if binding.startup().lifetime == false then
            gate = "launch-startup/blank [cases/blank.json] needs complete lifetime process accounting on " .. ctx.host
        end
        local folder, run = attempt({route, blank.experience}, nil, gate)
        if gate then
            -- The full alias must stop at the lifetime gate. An independent tree
            -- control reaches the same toolchain without claiming full host support.
            assert(not os.exists(path.join(folder, id)), "startup progressed through the lifetime gate")
            id = "leftover-process"
            local input = path.join(dir, "refusal-input.json")
            data.write(input, {[suite]={Program="unused-tree-control", Dependencies="unused-tree-control",
                                       Work=".data/refusal-packages"}})
            folder, run = attempt({"--test-inputs=" .. input, "test-case", suite .. "/" .. id}, id)
        end
        local failed = data.read(path.join(folder, id, "verification.json"))
        assert(failed.suite == suite and failed.run == run and failed.result == "fail" and
               failed.scope == (gate and "case" or "suite") and failed.id == id and failed.file == "cases/" .. id .. ".json",
               "wrong failed startup case")
    else
        local folder, run, reason = attempt({route})
        local start = data.read(path.join(folder, route == "world" and "world/partial.json" or "abi-started.json"))
        assert(start.subject == subject and start.run == run and start.suite == suite and start.scope == "suite" and
               start.offline == true and start.result ~= "pass", "wrong native receipt")
        if route == "world" then
            assert(start.result == "fail" and start.exitCode == 1 and start.error:find(reason, 1, true) and
                   start.counts.expected == expected and start.counts.executed == 0 and start.counts.passed == 0,
                   "wrong partial world refusal")
        end
    end
    return true
end
