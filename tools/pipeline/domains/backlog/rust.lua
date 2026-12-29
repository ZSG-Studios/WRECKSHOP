-- One libtest process for the selected filters of one native target. No case
-- can widen this into a workspace run, and focused evidence stays separate.
local function domain(ctx)
    return import("common",{rootdir=path.join(ctx.root,"tools/pipeline/domains/backlog"),anonymous=true})
end

local profiles = {
    client={features={"client"}},
    ["client-inline"]={features={"client"},inline=true},
    ["worker-check"]={package="wreckshop-worker",name="wreckshop-worker",features={},inline=true,
        source="game/runtime/addon-worker/src/main.rs",short="src/main.rs",total=81},
    ["worker-cli"]={package="wreckshop-worker",name="cli",kind="test",features={},inline=true,
        source="game/runtime/addon-worker/tests/cli.rs",short="tests/cli.rs",total=1},
    server={features={"server"}},
    ["trial-client"]={features={"client","gameplay-trial"}},
    ["trial-server"]={features={"server","gameplay-trial"}},
    ["worker-trace"]={package="wreckshop-worker",name="wreckshop-worker",features={},
        source="game/runtime/addon-worker/src/main.rs",short="src/main.rs",total=81},
    ["world-lib"]={package="wreckshop-world",name="wreckshop_world",kind="lib",features={},
        source="game/shared/world/src/lib.rs",short="src/lib.rs",total=3},
    ["world-integration"]={package="wreckshop-world",name="world",kind="test",features={},
        source="game/shared/world/tests/world.rs",short="tests/world.rs",total=21}
}

-- Existing product modules stay intact under their source reservations. A
-- declarative case owns only a pinned filter, runner target and source path.
local function inline_declaration(ctx,row)
    local file = path.join(ctx.root,row.source)
    local name = row.filter:match("([%w_]+)$")
    assert(os.isfile(file) and not os.islink(file),"Missing or linked native source " .. row.source)
    local signature = "#%[test%]%s+fn%s+" .. name .. "%s*%(%s*%)%s*"
    if row.group == "lifecycle" then signature = signature .. "%->%s*io::Result<%(%)>%s*" end
    local text = io.readfile(file)
    local _,finish = text:find(signature .. "{")
    assert(finish and not text:find(signature .. "{",finish+1),
           "Missing or repeated native test " .. row.filter .. " [" .. row.source .. "]")
end

local function inline_inventory(ctx,common,profile)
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
        assert(#all.cli == 1,"Expected one worker CLI test")
        filters[all.cli[1]] = true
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

local function check_source(ctx, spec)
    local name = spec.filter:match("([%w_]+)$")
    local owner, suffix = spec.source:match("^(game.-)/cases/(.+)$")
    local stem = suffix and suffix:match("^([%w_]+)/") or "mod"
    assert(name and owner and spec.id == name:gsub("_","-") and
           (suffix == name .. ".rs" or suffix == stem .. "/" .. name .. ".rs"), "Wrong native source name")
    local file = path.join(ctx.root,spec.source)
    local parent = path.join(ctx.root,owner,stem .. ".rs")
    assert(os.isfile(file) and not os.islink(file) and os.isfile(parent) and not os.islink(parent),
           "Missing or linked Rust case " .. spec.source)
    local body, coordinator = io.readfile(file),io.readfile(parent)
    local include = 'include!%(%s*"cases/' .. suffix:gsub("%.","%%.") .. '"%s*%)'
    local decl = "fn%s+" .. name .. "%s*%(%s*%)%s*{"
    assert(coordinator:find(include) and (body:find("#%[test%]%s+" .. decl)
        or (body:match("^%s*{") and coordinator:find(decl .. "%s*" .. include))),
        "Missing selector or included body " .. spec.filter .. " in " .. spec.source)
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

function run_batch(ctx, records, profile, sibling)
    local common = domain(ctx)
    local spec = assert(profiles[profile],"Unknown native role")
    assert(#records > 0,"Empty native test selection")
    common.host(ctx)
    local server
    if profile == "server" then
        server = import("server_contract",{rootdir=path.join(ctx.root,"tools/pipeline/domains/backlog"),anonymous=true})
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
    local scope = path.join(ctx.work_dir,"rust-" .. profile)
    assert(not os.exists(scope),"Preserving previous native evidence")
    os.mkdir(scope)
    local output = path.join(ctx.root,".data/build/native-tests",triple,profile)
    local flags = {"test","--locked","--offline","--frozen","--profile","dev","--color","never",
                   "--message-format=json","-p",spec.package or "wreckshop","--target",triple,"--target-dir",output}
    if spec.kind == "lib" then table.insert(flags,"--lib")
    else flags = table.join(flags,{"--" .. (spec.kind or "bin"),spec.name or "wreckshop"}) end
    if #spec.features > 0 then
        flags = table.join(flags,{"--no-default-features","--features",table.concat(spec.features,",")})
    end
    flags = table.join(flags,{"--","--exact","--test-threads=1"})
    local refs, ids, selected = {}, {}, {}
    for _, row in ipairs(records) do
        local label = ctx.name .. "/" .. row.id .. " [" .. row.source .. "]"
        assert(not ctx.cancelled() and not ids[row.id],label .. " cancelled or duplicate")
        if row.source_hold then
            assert(server or spec.inline,"Unexpected inline Rust source " .. label)
            inline_declaration(ctx,row)
        else
            check_source(ctx,row)
        end
        ids[row.id] = true
        table.insert(refs,label)
        table.insert(flags,row.filter)
        selected[#selected+1] = {id=row.id, file=row.file, filter=row.filter, source=row.source,
                                 source_hold=row.source_hold, group=row.group, windows_only=row.windows_only,
                                 sha256=common.sha256(path.join(ctx.root,row.source))}
    end
    local paths = {"Cargo.toml","Cargo.lock",".cargo","game","addons","experiences","tools/pipeline/core",
                   "tools/tests/expected.json","tools/tests/server-groups.json","tools/pipeline/domains/build",
                   "tools/pipeline/backends/" .. ctx.host,"tools/pipeline/domains/backlog","tools/tests/suites/" .. ctx.name}
    if not spec.package then table.insert(paths,"tools/pipeline/domains/daybreak/native") end
    if sibling then table.insert(paths,sibling.path) end
    local inputs,engine = common.snapshot(ctx,paths),common.engine(ctx)
    assert(not sibling or common.snapshot(ctx,{sibling.path}) == sibling.digest,"Sibling native inventory changed")
    common.write_json(path.join(scope,"request.json"),{profile=profile, target=triple, cases=selected,
                      inputs=inputs,engine_sha256=engine,scope=ctx.scope,result="incomplete"})
    local assets = path.join(scope,"assets")
    os.mkdir(assets)
    local harness,image,worker
    try {
        function ()
            local out, err = common.checked(ctx,"cargo",flags,"rust-" .. profile,{envs={BEVY_ASSET_ROOT=assets}})
            harness,image,worker = artifact(ctx,common,profile,output,triple,out,err,records)
            assert(inputs == common.snapshot(ctx,paths) and engine == common.engine(ctx),"Rust inputs changed during execution")
        end,
        catch {function(reason)
            common.write_json(path.join(scope,"failure.json"),{cases=selected,result="fail"})
            raise("%s failed in %s: %s",table.concat(refs,", "),scope,tostring(reason))
        end}
    }
    local passed = {}
    for _, item in ipairs(selected) do
        assert(not ctx.cancelled(),ctx.name .. "/" .. item.id .. " cancelled before evidence publication")
        assert(common.sha256(image) == harness,"Rust harness changed before receipt " .. item.filter)
        item.result,item.harness_sha256,item.harness = "pass",harness,image
        if worker then
            assert(common.sha256(worker.path) == worker.sha256,"Worker CLI executable changed")
            item.worker = worker
        end
        item.diagnostic = ctx.diagnostic == true
        common.write_json(path.join(scope,item.id,"result.json"),item)
        passed[#passed+1] = {id=item.id,file=item.file,result="pass"}
        if ctx.name ~= "native-world" and ctx.on_case then ctx.on_case(passed[#passed]) end
    end
    return passed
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
    local expected, pins, selected = {}, {}, {}
    local inline,sibling = inline_inventory(ctx,common,profile)
    for _, entry in ipairs(manifest.cases) do
        local where = ctx.name .. "/" .. entry.id .. " [" .. entry.file .. "]"
        assert(not ctx.cancelled() and not expected[entry.id] and entry.file == "cases/" .. entry.id .. ".json",where)
        local row = common.read_json(path.join(ctx.suite_dir,entry.file))
        assert(row.id == entry.id and type(row.filter)=="string" and type(row.source)=="string",where)
        for key in pairs(row) do
            assert(key == "id" or key == "filter" or key == "source" or
                   (inline and (key == "source_hold" or key == "windows_only")),where)
        end
        row.file,expected[entry.id] = entry.file,row
        local pin = row.id .. "=" .. row.filter .. "=" .. row.source
        if inline then
            assert(inline[row.filter] and type(row.windows_only) == "boolean" and
                   (row.source_hold == "reserved-writer" or row.source_hold == "daybreak" or
                    (profile == "client-inline" and row.source_hold == nil)) and
                   row.id == row.filter:match("([%w_]+)$"):gsub("_","-"),where .. " invalid declaration")
            inline[row.filter] = nil
            pin = pin .. "=" .. (row.source_hold or "split") .. "=" .. tostring(row.windows_only)
        end
        pins[#pins+1] = pin
    end
    assert(not inline or table.empty(inline),ctx.name .. " omitted a frozen declaration")
    local original = count - (extension and extension.count or 0)
    assert(original > 0 and common.digest(table.concat(pins,"\n",1,original)) == binding and
           (not extension or common.digest(table.concat(pins,"\n",original+1,count)) == extension.digest),
           ctx.name .. " ordered Rust selectors or sources changed")
    for i, entry in ipairs(ctx.cases) do
        local row = expected[entry.id]
        assert(row and row.file == entry.file and (ctx.scope == "case" or manifest.cases[i].id == row.id),
               ctx.name .. "/" .. entry.id .. " displaced or repeated")
        selected[i], expected[entry.id] = row,nil
    end
    return {suite=ctx.name,scope=ctx.scope,result="pass",cases=run_batch(ctx,selected,profile,sibling)}
end
