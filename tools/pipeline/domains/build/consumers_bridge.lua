-- Host-only helper. Cargo and all compiler settings come from the active backend.
local function domain(ctx, name)
    return import("tools.pipeline.domains.build." .. name, {rootdir=ctx.root, anonymous=true})
end

local function check_host(ctx, terminal, suite, id, e)
    assert(ctx.offline and ctx.host == ctx.target and ctx.host_arch == ctx.target_arch,
           "build evidence requires an offline native host")
    local slot, job, root = os.getenv("WRECKSHOP_VALIDATION_SLOT"), os.getenv("WRECKSHOP_VALIDATION_JOB"),
                            os.getenv("WRECKSHOP_VALIDATION_DATA")
    local step = os.getenv("WRECKSHOP_VALIDATION_STEP")
    if slot or job or root or step or ctx.slot or ctx.data_root then
        assert(suite == "history" and (id == "claim" or id == "receipt" or id == "retain"),
               "this operation requires the primary workspace")
        assert(slot and slot == ctx.slot and job and job == ctx.job and step and #step == 64
               and step:match("^[A-F0-9]+$") and ctx.phase and ctx.slot_driver
               and ctx.slot_driver.task == "ws-slot" and ctx.slot_driver.isolated == true and
               root == ctx.data_root and root == path.join(ctx.root,".data/tmp/validation-" .. slot)
               and ctx.cancelled and ctx.cancelled() == false, "wrong or inactive history registration")
        if e then
            assert(e.slot == slot and e.data == root and e.envs.WRECKSHOP_VALIDATION_SLOT == slot and
                   e.envs.WRECKSHOP_VALIDATION_JOB == job and e.envs.WRECKSHOP_VALIDATION_DATA == root,
                   "history helper belongs to another validation slot")
        end
    elseif e then
        assert(not e.slot and not e.envs.WRECKSHOP_VALIDATION_SLOT and
               not e.envs.WRECKSHOP_VALIDATION_JOB and not e.envs.WRECKSHOP_VALIDATION_DATA,
               "selected helper cannot supply primary evidence")
    end
    assert(terminal or not ctx.cancelled or not ctx.cancelled(), "build evidence cancelled")
end

function prepare(ctx, suite, id)
    check_host(ctx, false, suite, id)
    local core = import("tools.pipeline.core.build", {rootdir=ctx.root, anonymous=true})
    local e = core.env(ctx)
    check_host(ctx, false, suite, id, e)
    local output = path.join(e.data, "build", "verification", "evidence")
    local manifest = path.join(ctx.root, "tools", "pipeline", "domains", "build", "consumers_native", "Cargo.toml")
    core.cargo(ctx, {"build", "--offline", "--locked", "--manifest-path", manifest,
                     "--target", e.target_triple, "--target-dir", output}, {curdir=ctx.root})
    local binary = path.join(output, e.target_triple, "debug", "wreckshop-build-evidence" .. e.exe_suffix)
    assert(os.isfile(binary) and not os.islink(binary), "missing native evidence helper")
    return {binary=binary, digest=hash.sha256(binary), env=e, core=core, root=ctx.root}
end

function invoke(ctx, helper, suite, id, spec, work)
    check_host(ctx, (suite == "history" and id == "receipt" and spec.result ~= "pass") or
                    (suite == "consumers" and id == "finish" and spec.error), suite, id, helper.env)
    local e = helper.env
    assert(helper.root == ctx.root and hash.sha256(helper.binary) == helper.digest, "changed evidence helper")
    if ctx.slot then
        assert(path.directory(work) == path.join(ctx.data_root,"tmp") and not os.islink(work),
               "wrong validation evidence directory")
    end
    local request = path.join(work, "request.json")
    local observation = path.join(work, "observed.json")
    assert(not os.exists(request) and not os.exists(observation), "evidence path in use")
    local params = {schema=1, root=ctx.root, work=work, suite=suite, id=id, spec=spec,
                    host=ctx.host, target=e.target_triple, suffix=e.exe_suffix, git=e.git, gitSha=e.files.file_hash(e.git),
                    paths=e.paths, rust=e.rust, helper_sha256=helper.digest, home=os.getenv("USERPROFILE") or os.getenv("HOME")}
    local data = import("tools.pipeline.core.data", {rootdir=ctx.root, anonymous=true})
    local options = {curdir=ctx.root}
    if suite == "history" and (id == "stale" or (ctx.slot and id == "receipt")) then
        params.output, params.rustc, params.linker = e.output, e.rustc, e.linker
    end
    if id == "stale" and suite == "history" and os.isdir(path.join(ctx.root,".data/validation/website/build")) then
        -- A missing Node installation invalidates only the website receipt.
        try {
            function()
                local tools = domain(ctx, "installation").verify(e, false, {node=true})
                params.website = {node=tools, probe=e.packages.node.Probe}
            end,
            catch {function(err) params.website_error = tostring(err) end}
        }
    end
    if ctx.slot then
        params.slot, params.job, params.phase, params.data_root = ctx.slot, ctx.job, ctx.phase, ctx.data_root
        params.step = os.getenv("WRECKSHOP_VALIDATION_STEP")
        options.envs = {WRECKSHOP_VALIDATION_STEP=params.step}
        local ledger = path.join(ctx.root, ".data/tmp/validation-lifecycle")
        local function pin(file)
            assert(os.isfile(file) and not os.islink(file), "missing validation registration")
            return hash.sha256(file):upper()
        end
        params.registration = {marker=pin(path.join(ctx.data_root, ".validation-slot.json"))}
        for _, key in ipairs({"ticket","running","scope"}) do
            params.registration[key] = pin(path.join(ledger, ctx.slot .. "." .. key .. ".json"))
        end
        assert(ctx.cancelled() == false, "validation owner changed before request")
    end
    if (suite == "consumers" and not spec.error) or id == "artifacts-current" or id == "stale" then
        local freshness = domain(ctx, "freshness")
        local guest = domain(ctx, "guest_tools")
        local common = import("tools.pipeline.domains.backlog.common", {rootdir=ctx.root, anonymous=true})
        local task = table.copy(ctx)
        task.backlog_env, task.backlog_tools, task.work_dir = e, {}, work
        params.output = e.output
        local evidence = import("tools.pipeline.domains.verification.discovery.evidence", {rootdir=ctx.root, anonymous=true})
        local inventory = data.read(path.join(ctx.root, "tools/tests/expected.json"))
        params.contract = {}
        for _, item in ipairs(inventory.Packages) do
            if item.State == "current" then
                local contract = {record = evidence.record(inventory, item.Id), paths = freshness.guest_inputs(ctx, item)}
                -- Verify each SDK inventory once per request. A missing SDK
                -- invalidates only the languages that actually require it.
                try {
                    function() contract.sdk = guest.records(task,common,item.Language) end,
                    catch {function(err) contract.sdkError = tostring(err) end}
                }
                params.contract[item.Language] = contract
            end
        end
    end
    data.write(request, params)
    e.invoke(e, helper.binary, {"request", request}, options)
    if ctx.slot then check_host(ctx, false, suite, id, e) end
    local result = data.read(observation)
    assert(result.id == id and result.result == "pass" and hash.sha256(helper.binary) == helper.digest,
           "missing or mismatched evidence for " .. id)
    return result.observed, result.nativeImages
end

local function fresh(parent, name)
    local dir = path.join(parent, name)
    assert(not os.exists(dir) and not os.islink(dir), "evidence directory in use")
    os.mkdir(dir)
    return dir
end

local function checked_worker_digest(ctx,helper,data,observations)
    assert(type(observations) == "table" and #observations == 9,"Missing nine original artifact observations")
    local e = helper.env
    local digest
    for _, observed in ipairs(observations) do
        assert(type(observed.subject) == "string" and observed.subject:match("^addons/[a-z0-9]+/movement$") and
            type(observed.run) == "string" and observed.run:match("^[A-Za-z0-9_.-]+$") and
            not observed.run:find("..",1,true),"Invalid observed guest identity")
        local file = path.join(e.data,"validation",observed.subject,observed.run,"result.json")
        local raw = assert(io.readfile(file,{encoding="binary"}),"Missing original guest receipt")
        assert(e.files.digest(raw) == observed.receipt:upper(),"Original guest receipt changed after artifact validation")
        local original = data.decode(raw,file)
        assert(original.subject == observed.subject and original.run == observed.run and
            type(original.command) == "table" and table.concat(original.command,"\0") == table.concat(observed.command,"\0"),
            "Original guest command or identity changed")
        if original.command[3] == "check" or original.command[3] == "check-addon" then
            local actual = original.workerSha256
            assert(type(actual) == "string" and #actual == 64 and actual:match("^[0-9A-F]+$") and
                (not digest or digest == actual),"Checked guest receipts do not bind one worker")
            digest = actual
        else
            assert(not original.workerSha256,"Build-only guest claims a checked worker")
        end
        assert(e.files.file_hash(file) == observed.receipt:upper(),"Original guest receipt changed during readback")
    end
    return digest
end

local function build_startup_worker(ctx,helper,image,data,dir)
    local stdout = path.join(dir,"worker-build.jsonl")
    local stderr = path.join(dir,"worker-build.stderr")
    assert(not os.exists(stdout) and not os.islink(stdout) and not os.exists(stderr) and not os.islink(stderr),
        "Worker build streams already exist")
    local output = helper.core.cargo(ctx, {"build","-p","wreckshop-worker","--locked","--offline",
        "--message-format=json-render-diagnostics"}, {curdir=ctx.root,stdout=stdout,stderr=stderr})
    assert(helper.env.files.digest(output) == helper.env.files.file_hash(stdout),
        "Standalone worker Cargo stdout differs from retained bytes")
    local stderr_sha = helper.env.files.file_hash(stderr)
    local root = path.join(ctx.root,"game/runtime/addon-worker")
    local found,finished = false,false
    for line in output:gmatch("[^\r\n]+") do
        local row = data.decode(line,"Standalone worker Cargo output")
        assert(not finished,"Unexpected output after worker build terminal")
        if row.reason == "compiler-artifact" and type(row.executable) == "string" then
            assert(not found and row.target.name == "wreckshop-worker" and
                table.concat(row.target.kind,",") == "bin" and row.profile.test == false and
                path.absolute(row.executable) == image and
                path.absolute(row.manifest_path) == path.join(root,"Cargo.toml") and
                path.absolute(row.target.src_path) == path.join(root,"src/main.rs") and
                data.is_array(row.features) and #row.features == 0,
                "Unexpected standalone startup-worker artifact")
            found = true
        elseif row.reason == "build-finished" then
            assert(found and row.success == true,"Standalone worker build did not finish successfully")
            finished = true
        end
    end
    assert(finished and os.isfile(image) and os.filesize(image) > 0,"Missing standalone startup-worker executable")
    local image_sha = helper.env.files.file_hash(image)
    helper.env.files.write_record(path.join(dir,"worker-build.json"),{
        workerSha256=image_sha,stdoutSha256=helper.env.files.digest(output),stderrSha256=stderr_sha
    })
    return image_sha
end

function checks(ctx)
    check_host(ctx)
    assert(table.empty(ctx.inputs or {}), "this suite accepts no external inputs")
    local suite = domain(ctx, "suite")
    local data = import("tools.pipeline.core.data", {rootdir=ctx.root, anonymous=true})
    local frozen = data.read(path.join(ctx.root, "tools/tests/suites/build-consumers/inventory.json"))
    local expected = {"labeled-collisions", "retain-two-completions", "default-retention", "subject-eligibility",
                      "list-isolation", "stale-claims", "terminal-receipts", "upstream-check-staleness",
                      "missing-start-signal", "concurrent-claims", "ten-success-retirement-timing"}
    if ctx.name ~= "build-run-history" then
        expected = nil
        for _, row in ipairs(frozen.Suites) do
            if "build-" .. row.Id == ctx.name then expected = row.Cases end
        end
    end
    local manifest = import("tools.pipeline.core.registry", {rootdir=ctx.root, anonymous=true}).read(ctx.suite_dir)
    local published = data.read(path.join(ctx.root, "tools/tests/expected.json"))
    local count = ({["build-consumers"]=71, ["build-consumers-built"]=7, ["build-run-history"]=11})[ctx.name]
    local registered = 0
    for _, name in ipairs(published.RequiredSuites) do
        if name == ctx.name then registered = registered + 1 end
    end
    assert(registered == 1 and expected and #expected == count and published.RegisteredCounts[ctx.name] == count
           and manifest.name == ctx.name and #manifest.cases == count, "wrong frozen case inventory")
    local required = {}
    for _, id in ipairs(expected) do required[id] = true end
    for _, row in ipairs(manifest.cases) do
        assert(required[row.id] and row.file == "cases/" .. row.id .. ".json", "wrong case " .. row.id)
        required[row.id] = nil
    end
    assert(table.empty(required) and (ctx.scope ~= "suite" or #ctx.cases == #expected), "incomplete registration")
    local helper = ctx.consumer_helper or prepare(ctx)
    local function execute()
        local artifact_observations
        if ctx.name == "build-consumers-built" then
            assert(manifest.cases[1].id == "artifacts-current", "must establish current artifacts first")
            helper.core.cargo(ctx, {"build","--offline","--locked","--package","wreckshop"},
                              {curdir=ctx.root})
            if ctx.cases[1].id ~= "artifacts-current" then
                artifact_observations = invoke(ctx, helper, ctx.name, "artifacts-current", {products=9}, fresh(ctx.work_dir, "prerequisite"))
            end
        end
        return suite.run(ctx, function(current, row, spec, dir)
            assert(spec.id == row.id and spec.schema == 1, "case identity differs")
            if row.id == "validator-refuses" then
                helper.core.cargo(current, {"build","--offline","--locked","--package","wreckshop-dotnet-pack"},
                                  {curdir=current.root})
            end
            if current.name == "build-consumers-built" and row.id == "startup-worker" then
                local image = path.join(helper.env.output,"debug","wreckshop-worker"..helper.env.exe_suffix)
                local expected = checked_worker_digest(current,helper,data,artifact_observations)
                -- Never rewrite a worker required by an already validated check receipt.
                if not expected then expected = build_startup_worker(current,helper,image,data,dir) end
                assert(helper.env.files.file_hash(image) == expected,"Startup worker differs before native evidence")
                local failure, readback_failure
                try {
                    function()
                        local _,images = invoke(current, helper, current.name, row.id, spec, dir)
                        local actual = type(images) == "table" and images["wreckshop-worker"]
                        assert(type(actual) == "string" and actual:upper() == expected,
                            "Native startup-worker image differs from the selected worker")
                    end,
                    catch {function(err) failure = tostring(err) end}
                }
                try {
                    function()
                        assert(helper.env.files.file_hash(image) == expected,"Startup worker changed during native evidence")
                    end,
                    catch {function(err) readback_failure = tostring(err) end}
                }
                if failure then raise("%s%s",failure,readback_failure and ("; " .. readback_failure) or "") end
                if readback_failure then raise("%s",readback_failure) end
            else
                local observed = invoke(current, helper, current.name, row.id, spec, dir)
                if current.name == "build-consumers-built" and row.id == "artifacts-current" then
                    artifact_observations = observed
                end
            end
            return true
        end)
    end
    if ctx.name == "build-consumers-built" then
        return helper.env.files.exclusive(path.join(helper.env.data,"locks/native-products.lock"), execute)
    end
    return execute()
end

function action(ctx, suite, id, spec)
    local helper = ctx.consumer_helper
    if not helper then
        helper = prepare(ctx, suite, id)
        ctx.consumer_helper = helper
    end
    check_host(ctx, true, suite, id, helper.env)
    local parent
    if ctx.slot then parent = path.join(ctx.data_root, "tmp")
    else parent = path.join(ctx.root, ".data/tmp") end
    assert(not os.islink(parent), "linked evidence parent")
    local work = fresh(parent, "build-evidence-" .. hash.uuid4())
    return invoke(ctx, helper, suite, id, spec, work)
end
