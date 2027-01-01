-- One libtest process for the selected filters of one native target. No case
-- can widen this into a workspace run, and focused evidence stays separate.
local function domain(ctx)
    return import("common",{rootdir=path.join(ctx.root,"tools/pipeline/domains/backlog"),anonymous=true})
end

local profiles = {
    client={features={"client"}},
    ["client-inline"]={features={"client"}},
    ["worker-check"]={package="wreckshop-worker",name="wreckshop-worker",features={},
        source="game/runtime/addon-worker/src/main.rs",short="src/main.rs",total=85},
    ["worker-cli"]={package="wreckshop-worker",name="cli",kind="test",features={},
        source="game/runtime/addon-worker/tests/cli.rs",short="tests/cli.rs",total=3},
    server={features={"server"}},
    ["trial-client"]={features={"client","gameplay-trial"}},
    ["trial-server"]={features={"server","gameplay-trial"}},
    ["worker-trace"]={package="wreckshop-worker",name="wreckshop-worker",features={},
        source="game/runtime/addon-worker/src/main.rs",short="src/main.rs",total=85},
    ["world-lib"]={package="wreckshop-world",name="wreckshop_world",kind="lib",features={},
        source="game/shared/world/src/lib.rs",short="src/lib.rs",total=3},
    ["world-integration"]={package="wreckshop-world",name="world",kind="test",features={},
        source="game/shared/world/tests/world.rs",short="tests/world.rs",total=21}
}

-- The compatibility suite names are stable across physical case moves.
-- Cross-check their selector sets against the original target inventories.
local function supplemental_inventory(ctx,common,profile)
    local reference = common.read_json(path.join(ctx.root,"tools/tests/expected.json"))
    local all = reference.UnitTests
    local filters = {}
    local function include(names)
        assert(type(names) == "table" and #names > 0,"Missing native unit group")
        for _,name in ipairs(names) do
            assert(not filters[name],"Duplicate native selector " .. name)
            filters[name] = true
        end
    end
    local existing
    if profile == "client-inline" then
        existing = "native-rust-client"
        include(all.wreckshop)
        -- Registration covers every host. run_batch enforces the individual OS gates.
        local groups = {}
        for _,list in pairs(reference.HostUnitGroups) do
            local seen = {}
            for _,field in ipairs(list) do
                assert(not seen[field],"Repeated host unit group " .. field)
                if not groups[field] then include(reference[field]) end
                groups[field],seen[field] = true,true
            end
        end
    elseif profile == "worker-check" then
        existing = "native-rust-worker-trace"
        include(all.wreckshop_worker)
    elseif profile == "worker-cli" then
        assert(#all.cli == 3,"Expected three worker CLI tests")
        include(all.cli)
    else return end
    if existing then
        local relative = "tools/tests/suites/" .. existing
        local dir = path.join(ctx.root,relative)
        local before = common.snapshot(ctx,{relative})
        for _,item in ipairs(common.read_json(path.join(dir,"suite.json")).cases) do
            assert(item.file == "cases/" .. item.id .. ".json","Displaced original selector in " .. existing)
            local row = common.read_json(path.join(dir,item.file))
            assert(row.id == item.id and filters[row.filter],"Unknown or repeated original selector in " .. existing)
            filters[row.filter] = nil
        end
        return filters,{path=relative,digest=before}
    end
    return filters
end

local function artifact(ctx, common, config, output, triple, stdout, stderr, records)
    local json = import("core.base.json",{anonymous=true})
    local spec = profiles[config]
    local kind, name = spec.kind or "bin", spec.name or "wreckshop"
    local src, short = spec.source or "game/main.rs", spec.short or "main.rs"
    local function canonical(p) return path.absolute(p,ctx.root):gsub("\\","/") end
    local exe_suffix = common.host(ctx).exe_suffix
    local header, image, built, announced, complete = nil,nil,false,false,false
    local worker
    local expected, seen, passed = {},{},0
    for _, record in ipairs(records) do
        assert(not expected[record.filter],"Repeated native filter " .. record.filter)
        expected[record.filter] = record
    end
    for _, line in ipairs(common.lines(stderr)) do
        if line:match("^%s*Running%s+") then
            local title, binary = line:match("^%s*Running%s+(.+) %((.+)%)%s*$")
            assert(not header and title and binary,"Expected a single native Cargo harness")
            title = title:gsub("\\","/")
            local prefix = kind == "test" and "" or "unittests "
            assert(title == prefix .. src or title == prefix .. short, "Wrong harness source " .. title)
            header = canonical(binary)
        end
    end
    for _, line in ipairs(common.lines(stdout)) do
        if line:find("%S") then
            assert(not complete,"Trailing process output after native result")
            if not announced and line:sub(1,1) == "{" then
                local item = json.decode(line)
                if config == "worker-cli" then
                    worker = common.cli_worker(ctx,item,output,triple,worker,exe_suffix)
                end
                if item.reason == "build-finished" then
                    assert(not built and item.success == true,"Missing native compilation success")
                    built = true
                elseif item.reason == "compiler-artifact" and item.profile.test == true and
                       type(item.executable) == "string" then
                    assert(not image and item.target.name == name and table.concat(item.target.kind,",") == kind
                        and canonical(item.target.src_path) == canonical(src),"Unexpected Rust test target")
                    table.sort(item.features)
                    local expected_features = table.join({},spec.features)
                    table.sort(expected_features)
                    assert(table.concat(item.features,",") == table.concat(expected_features,","),"Wrong native features")
                    image = canonical(item.executable)
                end
            elseif line:match("^running ") then
                assert(built and not announced and line == "running " .. #records ..
                    (#records == 1 and " test" or " tests"),"Missing, duplicate or wrong Rust test count")
                announced = true
            elseif line:match("^test result:") then
                local n, filtered = line:match("^test result: ok%. (%d+) passed; 0 failed; 0 ignored; 0 measured; (%d+) filtered out; finished in [%d%.]+s$")
                assert(announced and tonumber(n) == #records and passed == #records and
                    (not spec.total or tonumber(filtered) == spec.total - #records), "Wrong Rust result totals")
                complete = true
            else
                local key = line:match("^test ([%w_:]+) %.%.%. ok$")
                local panics = line:match("^test ([%w_:]+) %- should panic %.%.%. ok$")
                local test = key or panics
                local record = expected[test]
                local must_panic = test == "server::live::timing::tests::rejects_origin_without_a_committed_tick"
                assert(announced and record and not seen[test] and (panics ~= nil) == must_panic,
                       "Unexpected, skipped, failed or repeated libtest result in " .. config)
                passed, seen[test] = passed + 1,true
            end
        end
    end
    assert(complete and image and header == image,"Rust executable, terminal result or header differs")
    local debug = path.join(output,triple,"debug")
    local rel = path.relative(image,debug):gsub("\\","/")
    local leaf = path.filename(image)
    local unit, suffix = leaf:match("^" .. name:gsub("%-","_") .. "%-(%x+)(.*)$")
    assert(unit and #unit == 16 and suffix == exe_suffix and
        (rel == "deps/" .. leaf or rel == "build/" .. (spec.package or "wreckshop") .. "/" .. unit .. "/out/" .. leaf),
        "Harness outside the selected native target " .. image)
    if config == "worker-cli" then assert(worker,"CLI test did not identify its worker executable") end
    return common.sha256(image),image,worker
end

local function with_native_receipts(common,scope,refs,selected,worker_root,operation,failure_context)
    local cleanup_recorded
    local function record_fixture_cleanup(result)
        local empty = os.isdir(worker_root) and not os.islink(worker_root) and
            #os.match(path.join(worker_root,"*"),"a",{hidden=true}) == 0
        common.write_json(path.join(scope,"fixture-cleanup.json"),
                          {root=worker_root,cases=selected,empty=empty,result=empty and result or "fail"})
        cleanup_recorded = true
        return empty
    end
    try {
        function ()
            operation()
            if worker_root then
                assert(record_fixture_cleanup("pass"),"Worker fixtures were not cleaned up")
            end
        end,
        catch {function(reason)
            if worker_root and not cleanup_recorded then
                try {
                    function () record_fixture_cleanup("fail") end,
                    catch {function(cleanup_error)
                        print("Could not record worker fixture cleanup: " .. tostring(cleanup_error))
                    end}
                }
            end
            try {
                function ()
                    local failure = {cases=selected,result="fail"}
                    if failure_context then failure.worker_launch_fixture = failure_context end
                    common.write_json(path.join(scope,"failure.json"),failure)
                end,
                catch {function(receipt_error)
                    print("Could not record native failure receipt: " .. tostring(receipt_error))
                end}
            }
            raise("%s failed in %s: %s",table.concat(refs,", "),scope,tostring(reason))
        end}
    }
end

-- This registered control injects only a primary error, after creating real
-- isolated fixture state. The same runner catch must publish both receipts.
local function check_worker_failure_receipts(common,scope,item)
    local control = path.join(scope,"fixture-failure-control")
    assert(not os.exists(control) and not os.islink(control),"Preserving prior worker cleanup control")
    os.mkdir(control)
    for _,name in ipairs({"clean","dirty"}) do
        local actual = path.join(control,name)
        local fixtures = path.join(actual,"fixtures")
        os.mkdir(actual)
        os.mkdir(fixtures)
        local retained = path.join(fixtures,"retained.json")
        if name == "dirty" then common.write_json(retained,{id=item.id}) end
        local primary = "expected worker fixture failure: " .. name
        local observed
        try {
            function ()
                with_native_receipts(common,actual,{item.id},{item},fixtures,function () raise("%s",primary) end)
            end,
            catch {function(reason) observed = tostring(reason) end}
        }
        assert(observed and observed:find(actual,1,true) and observed:find(primary,1,true),
               "Worker fixture control lost its original failure")
        local failed = common.read_json(path.join(actual,"failure.json"))
        local cleanup = common.read_json(path.join(actual,"fixture-cleanup.json"))
        assert(failed.result == "fail" and #failed.cases == 1 and failed.cases[1].id == item.id and
               cleanup.result == "fail" and #cleanup.cases == 1 and cleanup.cases[1].id == item.id and
               cleanup.root == fixtures and cleanup.empty == (name == "clean"),
               "Incorrect original worker fixture failure receipts")
        assert(not os.exists(path.join(actual,"result.json")) and
               (name == "clean" or common.read_json(retained).id == item.id),
               "Worker fixture control published success or removed dirty evidence")
    end
end

local ordinary_client_start_sources = {
    ["tools/pipeline/domains/launch/native/src/steady_initial_protocol.rs"] = true,
    ["tools/pipeline/domains/launch/native/src/cases/fixed_original_variants_and_default.rs"] = true,
    ["tools/pipeline/domains/launch/native/src/cases/crossed_invalid_and_trailing_fields_refuse.rs"] = true,
}

-- Use the same readback bytes as the native request, but exclude runner source,
-- registry files, unrelated assets and selector order from Cargo freshness.
local function harness_fingerprint(files,snapshot,client,trial)
    local material = {}
    for _,file in ipairs({"Cargo.toml","Cargo.lock",".cargo/config.toml","game/Cargo.toml","game/main.rs"}) do
        material[file] = assert(snapshot[file],"Missing server compile input " .. file)
    end
    for file,digest in pairs(snapshot) do
        local rust = file:match("^game/server/.*%.rs$") or file:match("^game/shared/.*%.rs$")
            or file:match("^game/cases/main/.*%.rs$")
            or (file:match("^game/runtime/.*%.rs$") and not file:match("^game/runtime/addon%-worker/"))
            or file == "game/runtime/addon-worker/src/job.rs"
        local package = file:match("^addons/[^/]+/movement/addon%.toml$")
            or file:match("^addons/[^/]+/movement/[^/]+/profile%.toml$")
            or file:match("^experiences/movement/experience%.toml$")
            or file:match("^experiences/movement/[^/]+/profile%.toml$")
        local presenter = "game/client/play/cases/presenter_order/"
        local client_source = client and (file:match("^game/client/.*%.rs$")
            or file == presenter .. "presenter_a.txt" or file == presenter .. "presenter_b.txt"
            or (not trial and ordinary_client_start_sources[file]))
        if rust or package or client_source then material[file] = digest end
    end
    return files.fingerprint(material)
end

function server_harness_fingerprint(files,snapshot)
    return harness_fingerprint(files,snapshot,false)
end

function client_harness_fingerprint(files,snapshot,trial)
    return harness_fingerprint(files,snapshot,true,trial)
end

-- Hold the exact Cargo-selected image while its create-only receipts are written.
function with_held_harness(job,env,image,expected,publish)
    local private = import("tools.pipeline.domains.build.private_files",{rootdir=job.root,anonymous=true})
    local pcall = import("lib.lua.pcall",{anonymous=true})
    assert(not job.cancelled() and not env.role_start,"Inactive or shared Rust receipt hold")
    local start = env.role_start
    local function confirm()
        assert(start and env.role_start == start and os.isfile(image) and not os.islink(image),"Rust receipt hold changed")
        private.confirm_role_start(env)
    end
    local function check()
        assert(not job.cancelled(),"Rust receipt publication cancelled")
        confirm()
        assert(not job.cancelled(),"Rust receipt publication cancelled")
    end
    local ok,result = pcall(function()
        assert(os.isdir(path.directory(image)) and not os.islink(path.directory(image)),
            "Rust receipt harness directory unavailable or linked")
        private.begin_role_start(job,env)
        start = env.role_start
        assert(start,"Rust receipt holder unavailable")
        start.holder.hold("tree",path.directory(image))
        start.holder.hold("file",image)
        check()
        assert(env.files.file_hash(image) == expected,"Rust harness changed before held receipts")
        return publish(check)
    end)
    -- Errors and cancellation still need the final digest, confirmation by the
    -- original holder and confirmed release. Preserve the original error first.
    local errors = {}
    if not ok then table.insert(errors,tostring(result)) end
    local function finish(label,action)
        local done,reason = pcall(action)
        if not done then table.insert(errors,label .. ": " .. tostring(reason)) end
    end
    if start then
        finish("Rust harness end digest",function()
            assert(env.files.file_hash(image) == expected,"Rust harness changed during held receipts")
        end)
        finish("Rust harness end hold",confirm)
        finish("Rust harness release",function() private.end_role_start(env) end)
    end
    if #errors > 0 then raise("%s",table.concat(errors,"\n")) end
    assert(not job.cancelled(),"Rust receipt publication cancelled")
    return result
end

local function run_selected(ctx, common, spec, triple, output, records, profile, sibling)
    local scope = path.join(ctx.work_dir,"rust-" .. profile)
    assert(not os.exists(scope) and not os.islink(scope),"Preserving previous native evidence")
    os.mkdir(scope)
    local flags = {"test","--locked","--offline","--frozen","--profile","dev","--color","never",
                   "--message-format=json","-p",spec.package or "wreckshop","--target",triple,"--target-dir",output}
    if spec.kind == "lib" then table.insert(flags,"--lib")
    else flags = table.join(flags,{"--" .. (spec.kind or "bin"),spec.name or "wreckshop"}) end
    if #spec.features > 0 then
        flags = table.join(flags,{"--no-default-features","--features",table.concat(spec.features,",")})
    end
    flags = table.join(flags,{"--","--exact","--test-threads=1"})
    local paths = {"Cargo.toml","Cargo.lock",".cargo","game","addons","experiences","tools/pipeline/core",
                   "tools/tests/expected.json","tools/tests/server-groups.json","tools/pipeline/domains/build",
                   "tools/pipeline/backends/" .. ctx.host,"tools/pipeline/domains/backlog","tools/tests/suites/" .. ctx.name,
                   "tools/addons/dotnet/pack/Cargo.toml"}
    if ctx.host == "windows" then table.insert(paths,"tools/windows/zig.rs") end
    if ctx.host == "windows" and ctx.target == "windows" and
        (profile == "client" or profile == "client-inline") then
        for file in pairs(ordinary_client_start_sources) do table.insert(paths,file) end
    end
    if not spec.package then table.insert(paths,"tools/pipeline/domains/daybreak/native") end
    if sibling then table.insert(paths,sibling.path) end
    local opts = {rootdir=ctx.root,anonymous=true}
    local hold = false
    if not spec.package and ctx.name == "native-rust-" .. profile then
        local verification = import("tools.pipeline.core.verification_sources",opts)
        hold = verification.receipt_holder_eligible(ctx, ctx.name, ctx.scope)
        if hold then table.join2(paths,verification.receipt_holder_inputs()) end
    end
    local files = common.build_env(ctx).files
    local snapshot = files.snapshot(ctx.root,paths)
    local inputs,engine = files.fingerprint(snapshot),common.engine(ctx)
    local harness_input,harness_variable
    if ctx.host == "windows" and not ctx.slot and ctx.name == "native-rust-" .. profile then
        if profile == "server" or profile == "trial-server" then
            harness_input = server_harness_fingerprint(files,snapshot)
            harness_variable = "WRECKSHOP_TEST_SERVER_INPUT_SHA256"
        elseif profile == "client" or profile == "client-inline" or profile == "trial-client" then
            harness_input = client_harness_fingerprint(files,snapshot,profile == "trial-client")
            harness_variable = "WRECKSHOP_TEST_CLIENT_INPUT_SHA256"
        end
    end
    local sources = import("rust_source",{rootdir=path.join(ctx.root,"tools/pipeline/domains/backlog"),anonymous=true})
    local refs, ids, selected = {}, {}, {}
    for _, row in ipairs(records) do
        local label = ctx.name .. "/" .. row.id .. " [" .. row.source .. "]"
        assert(not ctx.cancelled() and not ids[row.id],label .. " cancelled or duplicate")
        local parent, parent_sha, body_sha = sources.check(ctx,row,profile)
        assert(snapshot[parent] == parent_sha and snapshot[row.source] == body_sha,
               "Rust case source changed during selection " .. label)
        ids[row.id] = true
        table.insert(refs,label)
        table.insert(flags,row.filter)
        selected[#selected+1] = {id=row.id, file=row.file, filter=row.filter, source=row.source,
                                 declaration=parent, declaration_sha256=parent_sha,
                                 group=row.group, windows_only=row.windows_only,
                                 sha256=body_sha}
    end
    assert(not sibling or common.snapshot(ctx,{sibling.path}) == sibling.digest,"Sibling native inventory changed")
    local launch_fixture, fixture_request, fixture, fixture_binding, fixture_binding_sha, failure_context
    if profile == "server" then
        launch_fixture = import("tools.pipeline.domains.backlog.worker_launch_fixture", opts)
        fixture_request = launch_fixture.request(ctx, selected)
    end
    local request_path = path.join(scope,"request.json")
    common.write_json(request_path,{profile=profile,target=triple,cases=selected,inputs=inputs,
                      engine_sha256=engine,scope=ctx.scope,result="incomplete",
                      harness_input_sha256=harness_input,worker_launch_fixture=fixture_request})
    if fixture_request then
        failure_context = {phase="probe-preparation",request_sha256=common.sha256(request_path),
                           cases=fixture_request.cases,process=fixture_request.process}
    end
    local assets = path.join(scope,"assets")
    os.mkdir(assets)
    local envs = {BEVY_ASSET_ROOT=assets}
    if harness_variable then envs[harness_variable] = harness_input end
    local worker_root
    if profile == "worker-check" then
        assert(ctx.name == "native-rust-worker-check" and path.is_absolute(scope),
               "Worker check needs its registered absolute scratch root")
        worker_root = path.join(scope,"fixtures")
        assert(not os.exists(worker_root) and not os.islink(worker_root),"Preserving previous worker fixtures")
        os.mkdir(worker_root)
        envs.WRECKSHOP_WORKER_CHECK_ROOT = worker_root
    end
    local harness,image,worker,job,env
    with_native_receipts(common,scope,refs,selected,worker_root,function ()
        if fixture_request then
            fixture = launch_fixture.prepare(ctx, common, scope, triple, fixture_request)
            assert(common.sha256(request_path) == failure_context.request_sha256, "Worker launch request changed")
            fixture_binding = path.join(scope,fixture_request.binding)
            assert(not os.exists(fixture_binding) and not os.islink(fixture_binding),
                   "Worker launch fixture binding already exists")
            common.write_json(fixture_binding,{request_sha256=failure_context.request_sha256,proof=fixture})
            fixture_binding_sha = common.sha256(fixture_binding)
            failure_context.binding_sha256 = fixture_binding_sha
            failure_context.phase = "harness-preparation"
            envs.WRECKSHOP_TEST_L198_PROBE = fixture.image
        end
        if hold then
            local process = import("tools.pipeline.domains.launch.process",opts)
            job = table.copy(ctx)
            job._launch_environment = nil
            job.work_dir = path.join(ctx.work_dir,"rh")
            job.launch_record = {processes=import("tools.pipeline.core.data",opts).array()}
            assert(not os.exists(job.work_dir) and not os.islink(job.work_dir),"Preserving prior Rust holder")
            os.mkdir(job.work_dir)
            process.prepare(job)
            env = process.environment(job)
        end
        if fixture then
            launch_fixture.confirm(common, fixture)
            failure_context.phase = "cargo"
        end
        local out, err = common.checked(ctx,"cargo",flags,"rust-" .. profile,{envs=envs})
        if fixture then
            failure_context.phase = "harness-readback"
            launch_fixture.confirm(common, fixture)
        end
        harness,image,worker = artifact(ctx,common,profile,output,triple,out,err,records)
        assert(inputs == common.snapshot(ctx,paths) and engine == common.engine(ctx),"Rust inputs changed during execution")
        if worker_root then
            for _,item in ipairs(selected) do
                if item.id == "the-command-runs-the-cases-for-a-script-guest" then
                    assert(not ctx.cancelled(),"Worker check cancelled before fixture failure control")
                    check_worker_failure_receipts(common,scope,item)
                end
            end
        end
    end,failure_context)
    local function publish(check)
        local passed = {}
        for _, item in ipairs(selected) do
            assert(not ctx.cancelled(),ctx.name .. "/" .. item.id .. " cancelled before evidence publication")
            if check then check()
            else assert(common.sha256(image) == harness,"Rust harness changed before receipt " .. item.filter) end
            item.result,item.harness_sha256,item.harness = "pass",harness,image
            if worker then
                assert(common.sha256(worker.path) == worker.sha256,"Worker CLI executable changed")
                item.worker = worker
            end
            if fixture and launch_fixture.binds(item.id) then
                launch_fixture.confirm(common, fixture)
                assert(common.sha256(request_path) == failure_context.request_sha256 and
                       common.sha256(fixture_binding) == fixture_binding_sha, "Worker launch binding changed")
                item.worker_launch_fixture = fixture
                item.worker_launch_fixture_binding_sha256 = fixture_binding_sha
            end
            item.diagnostic = ctx.diagnostic == true
            common.write_json(path.join(scope,item.id,"result.json"),item)
            if check then check() end
            passed[#passed+1] = {id=item.id,file=item.file,result="pass"}
            if not check and ctx.name ~= "native-world" and ctx.on_case then ctx.on_case(passed[#passed]) end
        end
        return passed
    end
    if hold then
        local passed = with_held_harness(job,env,image,harness,publish)
        -- The retained leaves are observations until the hold and release pass.
        if ctx.on_case then
            for _, item in ipairs(passed) do
                assert(not ctx.cancelled(),"Rust receipt publication cancelled")
                ctx.on_case(item)
            end
        end
        return passed
    end
    return publish()
end

local focused_targets = {["client-inline"]="ci", ["worker-check"]="wc", ["trial-client"]="tc", client="cl", server="sv"}
local focused_cases = {
    ["native-rust-trial-client/failed-formation-preserves-the-unpaired-action"]=true,
    ["native-rust-client/ambiguous-game-peer-row-contains-no-inferred-identity"]=true,
    ["native-rust-client/committed-game-peer-row-preserves-full-width-identity"]=true,
    ["native-rust-client/original-script-row-retains-host-digest-and-record-sequence"]=true,
    ["native-rust-server/ambiguous-game-peer-row-contains-no-inferred-identity"]=true,
    ["native-rust-server/committed-game-peer-row-preserves-full-width-identity"]=true,
    ["native-rust-server/original-script-row-retains-host-digest-and-record-sequence"]=true,
    ["native-rust-client-inline/contact-denial-host-bound-to-allocated-capture"]=true,
    ["native-rust-client-inline/contact-denial-client-scope-is-full-width-correlation-only"]=true,
    ["native-rust-client-inline/contact-denial-rejects-original-capture-mismatch"]=true,
    ["native-rust-client-inline/contact-denial-rejects-extra-fields-and-unknown-role"]=true,
    ["native-rust-client-inline/contact-denial-rejects-wrong-vector-and-missing-script"]=true,
    ["native-rust-client-inline/contact-denial-rejects-replacement-attempt-and-zero-scope"]=true,
    ["native-rust-server/contact-denial-host-bound-to-allocated-capture"]=true,
    ["native-rust-server/contact-denial-client-scope-is-full-width-correlation-only"]=true,
    ["native-rust-server/contact-denial-rejects-original-capture-mismatch"]=true,
    ["native-rust-server/contact-denial-rejects-extra-fields-and-unknown-role"]=true,
    ["native-rust-server/contact-denial-rejects-wrong-vector-and-missing-script"]=true,
    ["native-rust-server/contact-denial-rejects-replacement-attempt-and-zero-scope"]=true
}


-- These paired-start cases can share the ordinary Windows client test cache.
local warm_client_cases = {
    ["paired-selection-binds-mode-role-and-layout"]=true,
    ["paired-initial-layout-preserves-window-controls"]=true,
    ["steady-initial-descriptor-preserves-ordinary-defaults"]=true,
    ["marker-binds-original-attempt-and-preserves-trace-suffix"]=true,
    ["only-a-ready-client-can-consume-release-once"]=true,
    ["local-exit-precedes-paired-release"]=true
}

local function focused_case_output(ctx, common, env, target_name)
    local run = path.directory(ctx.work_dir)
    assert(run == path.join(ctx.root,".data/validation/verification",ctx.run_id),
           "Focused native cases require a primary verification workspace")
    local id = ctx.run_id:lower()
    local name = id:gsub("-", "")
    assert(#name == 32 and name:match("^[0-9a-f]+$") and
           id == table.concat({name:sub(1,8),name:sub(9,12),name:sub(13,16),name:sub(17,20),name:sub(21)},"-"),
           "Invalid focused native run ID")
    local directory = path.join(ctx.root,".data/tmp",name)
    local locator = path.join(run,"focused-native-target.json")
    if not os.exists(locator) and not os.islink(locator) then
        assert(not os.exists(directory) and not os.islink(directory),"Reused focused native target")
        env.files.directory(directory)
        common.write_json(locator,{directory=name})
    end
    assert(os.isfile(locator) and not os.islink(locator),"Invalid focused native target locator")
    assert(common.read_json(locator).directory == name and os.isdir(directory) and not os.islink(directory),
           "Changed focused native target ownership")
    return path.join(directory,target_name)
end

function run_batch(ctx, records, profile, sibling, collect)
    local common = domain(ctx)
    local spec = assert(profiles[profile],"Unknown native role")
    assert(#records > 0,"Empty native test selection")
    common.host(ctx)
    if profile == "server" then
        local server = import("server_contract",{rootdir=path.join(ctx.root,"tools/pipeline/domains/backlog"),anonymous=true})
        server.selected(ctx,common,records)
    end
    if not common.backend(ctx).capabilities().windows_diagnostics then
        for _,row in ipairs(records) do
            local gated = row.windows_only or row.filter:match("^client::play::peer_observation::") or
                row.filter:match("^shared::diagnostics::wire::script_load_wire_tests::") or
                (row.filter:match("^server::live::timing::tests::") and
                 row.filter ~= "server::live::timing::tests::startup_probe_captures_zero_fence_and_first_solve")
            assert(not gated,ctx.name .. "/" .. row.id .. " [" .. row.source .. "] requires Windows diagnostics")
        end
    end
    local env = common.build_env(ctx)
    local triple = assert(env.target_triple,"Missing native Cargo triple")
    -- Shorten the Windows Cargo target directory without changing the profile ID.
    local target_name = profile
    if env.host == "windows" then
        if profile == "worker-check" then target_name = "wc"
        elseif profile == "worker-trace" then target_name = "wt" end
    end
    local output = path.join(ctx.root,".data/build/native-tests",triple,target_name)
    if env.host == "windows" and ctx.scope == "case" and #records == 1 and ctx.run_id and
       path.directory(ctx.work_dir) == path.join(ctx.root,".data/validation/verification",ctx.run_id) then
        local row = records[1]
        local binding = (profile == "client-inline" or profile == "worker-check") and
                        row.source:match("^game/runtime/bindings/live/cases/tests/")
        if binding or focused_cases[ctx.name .. "/" .. row.id] then
            output = focused_case_output(ctx,common,env,focused_targets[profile])
        elseif profile == "client-inline" and ctx.name == "native-rust-client-inline" and
               ctx.target == "windows" and ctx.host_arch == "x86_64" and ctx.target_arch == "x86_64" and
               triple == "x86_64-pc-windows-gnullvm" and warm_client_cases[row.id] then
            output = path.join(ctx.root,".data/build/native-tests",triple,"client")
        end
    end
    -- Keep same-profile invocations exclusive until their harness receipts
    -- are sealed. Cargo releases its target lock before that step.
    local pending_assertion
    return env.files.exclusive(path.join(output,"native-suite.lock"),function()
        if ctx.native_case_assertion then
            ctx.defer_native_assertion_receipt = function(publish)
                assert(not pending_assertion, "Native assertion receipt already deferred")
                pending_assertion = publish
            end
        end
        local passed = run_selected(ctx,common,spec,triple,output,records,profile,sibling)
        if collect then collect(passed) end
        return passed
    end,function(failure)
        ctx.defer_native_assertion_receipt = nil
        if failure and pending_assertion then pending_assertion() end
    end)
end

function run(ctx,profile,count,binding,extension)
    local common = domain(ctx)
    assert(ctx.name == "native-rust-" .. profile and (ctx.scope == "suite" or ctx.scope == "case"),"Wrong native scope")
    for key,value in pairs(ctx.inputs) do
        assert(common.option(key,value,ctx),"Invalid native Rust input " .. tostring(key))
    end
    local manifest = common.read_json(path.join(ctx.suite_dir,"suite.json"))
    assert(manifest.schema == 1 and manifest.name == ctx.name and manifest.coordinator == "run.lua" and
           #manifest.cases == count and #ctx.cases == (ctx.scope == "suite" and count or 1),"Native case count differs")
    local expected, pins, selected, physical = {}, {}, {}, {}
    local required,sibling = supplemental_inventory(ctx,common,profile)
    local sources = import("rust_source",{rootdir=path.join(ctx.root,"tools/pipeline/domains/backlog"),anonymous=true})
    for _, entry in ipairs(manifest.cases) do
        local where = ctx.name .. "/" .. entry.id .. " [" .. entry.file .. "]"
        assert(not ctx.cancelled() and not expected[entry.id] and entry.file == "cases/" .. entry.id .. ".json",where)
        local row = common.read_json(path.join(ctx.suite_dir,entry.file))
        assert(row.id == entry.id and type(row.filter)=="string" and type(row.source)=="string" and
               not physical[row.source] and entry.native_source == sources.parent(row.source),where)
        physical[row.source] = true
        for key in pairs(row) do
            assert(key == "id" or key == "filter" or key == "source" or
                   (required and key == "windows_only"),where)
        end
        row.file,expected[entry.id] = entry.file,row
        local pin = row.id .. "=" .. row.filter .. "=" .. row.source
        if required then
            assert(required[row.filter] and type(row.windows_only) == "boolean" and
                   row.id == row.filter:match("([%w_]+)$"):gsub("_","-"),where .. " invalid declaration")
            required[row.filter] = nil
            pin = pin .. "=split=" .. tostring(row.windows_only)
        end
        pins[#pins+1] = pin
    end
    assert(not required or table.empty(required),ctx.name .. " omitted a frozen declaration")
    local original = count - (extension and extension.count or 0)
    assert(original > 0 and common.digest(table.concat(pins,"\n",1,original)) == binding and
           (not extension or common.digest(table.concat(pins,"\n",original+1,count)) == extension.digest),
           ctx.name .. " ordered Rust selectors or sources changed")
    for i, entry in ipairs(ctx.cases) do
        local row = expected[entry.id]
        assert(row and row.file == entry.file and entry.native_source == sources.parent(row.source) and
               (ctx.scope == "case" or manifest.cases[i].id == row.id),
               ctx.name .. "/" .. entry.id .. " displaced or repeated")
        selected[i], expected[entry.id] = row,nil
    end
    return {suite=ctx.name,scope=ctx.scope,result="pass",cases=run_batch(ctx,selected,profile,sibling)}
end
