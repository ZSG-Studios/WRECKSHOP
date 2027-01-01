-- Keep the full libtest identities independent of the manifest and file names.
local names = {
    "bundle::tests::encodes_the_envelope_byte_for_byte",
    "bundle::tests::refuses_what_the_loader_would_refuse",
    "bundle::tests::refuses_an_oversized_bundle",
    "check::tests::accepts_the_whole_mono_abi",
    "check::tests::refuses_a_missing_export",
    "check::tests::refuses_an_extra_export",
    "check::tests::refuses_a_wrong_export_signature",
    "check::tests::refuses_a_wrong_import",
    "check::tests::refuses_wrong_memory_limits",
    "check::tests::refuses_a_start_function",
    "check::tests::refuses_a_missing_changed_or_reordered_framework",
    "check::tests::refuses_truncated_and_oversized_modules",
    "check::tests::escapes_a_name_from_the_input",
    "check::tests::accepts_the_matching_bundle",
    "check::tests::refuses_a_missing_changed_or_reordered_assembly",
    "check::tests::refuses_a_truncated_bundle",
    "check::tests::refuses_a_wrong_tag_version_and_padding",
    "check::tests::refuses_an_oversized_bundle",
    "image::tests::packs_a_small_module_to_the_expected_bytes",
    "image::tests::updates_an_existing_data_count",
    "image::tests::refuses_another_import_count",
    "image::tests::refuses_a_missing_marker",
    "image::tests::refuses_a_marker_with_another_body",
    "image::tests::refuses_too_many_sections",
    "image::tests::refuses_truncated_and_foreign_files",
    "image::tests::refuses_an_oversized_module",
    "image::tests::accepts_only_plain_assembly_names",
    "files::tests::read_stops_past_the_limit",
    "files::tests::lists_no_more_than_the_limit",
    "files::tests::skips_a_link",
    "output::tests::removes_only_the_failed_output_it_created",
    "tests::refuses_an_argument_that_is_not_unicode",
}

local function mapping()
    local by_id = {}
    for _, name in ipairs(names) do
        local owner, leaf = name:match("^(%w+)::tests::([%w_]+)$")
        if not owner then owner, leaf = "main", name:match("^tests::([%w_]+)$") end
        local id = owner .. "-" .. leaf:gsub("_", "-")
        assert(not by_id[id], "duplicate native test " .. id)
        by_id[id] = {name = name, owner = owner, leaf = leaf, source = "tests/" .. owner .. "/" .. leaf .. ".rs"}
    end
    return by_id
end

local workspace_members = {
    "game/Cargo.toml", "game/runtime/addon-worker/Cargo.toml", "game/shared/world/Cargo.toml"
}

function input_paths()
    return table.join({"Cargo.toml", "Cargo.lock", ".cargo/config.toml",
        "tools/addons/dotnet/pack", "tools/pipeline/domains/build/pack.lua", "tools/tests/suites/build-dotnet-pack"},
        workspace_members)
end

local function inputs(ctx)
    local files = import("tools.pipeline.domains.build.files", {rootdir = ctx.root, anonymous = true})
    return files.snapshot(ctx.root, input_paths())
end

local function equal_files(before, after)
    for name, digest in pairs(before) do assert(after[name] == digest, "stale packer input " .. name) end
    for name in pairs(after) do assert(before[name], "new packer input " .. name) end
end

local function canonical(file, root)
    return (path.absolute(file, root):gsub("\\", "/"))
end

local function execute(ctx, selected, work)
    local json = import("core.base.json")
    local build = import("tools.pipeline.core.build", {rootdir = ctx.root, anonymous = true})
    local env = build.env(ctx)
    local target = assert(env.target_triple)
    -- Keep the native Cargo target short without moving the selection's logs.
    local run = path.directory(work)
    local selection = path.filename(work):match("^([1-9]%d*)%-build%-dotnet%-pack$")
    assert(work == ctx.work_dir and selection and ctx.run_id == path.filename(run) and
           run == path.join(ctx.root, ".data", "validation", "verification", ctx.run_id) and
           os.isdir(work) and not os.islink(work) and os.isdir(run) and not os.islink(run),
           "Wrong packer verification root")
    local target_dir = "d" .. selection
    local output = path.join(run, target_dir)
    assert(not os.exists(output) and not os.islink(output), "Existing or linked packer target")
    local flags = {"test", "--locked", "--offline", "--color", "never", "--message-format=json",
                   "--package", "wreckshop-dotnet-pack", "--bin", "wreckshop-dotnet-pack",
                   "--target", target, "--target-dir", output, "--", "--format", "pretty"}
    local wanted, count = {}, 0
    for _, test in ipairs(selected) do
        assert(not wanted[test.name], "duplicate test " .. test.name)
        wanted[test.name], count = true, count + 1
    end
    if count == 1 then
        table.insert(flags, "--exact")
        table.insert(flags, selected[1].name)
    end
    assert(not ctx.cancelled(), "cancelled before packer tests")
    local stdout, stderr = build.cargo(ctx, flags, {
        curdir = ctx.root,
        stdout = path.join(work, "stdout.log"),
        stderr = path.join(work, "stderr.log"),
    })
    local artifact, running, announced, passed, terminal = nil, nil, false, 0, false
    for line in stderr:gmatch("[^\r\n]+") do
        if line:match("^%s*Running%s+") then
            local source, binary = line:match("^%s*Running unittests (.+) %((.+)%)%s*$")
            assert(source and not running, "wrong or duplicate packer harness: " .. line)
            source = source:gsub("\\", "/")
            assert(source == "src/main.rs" or source == "tools/addons/dotnet/pack/src/main.rs", source)
            running = canonical(binary, ctx.root)
        end
    end
    for line in stdout:gmatch("[^\r\n]+") do
        assert(not terminal, "unexpected output after libtest summary")
        if line:sub(1, 1) == "{" and not announced then
            local item = json.decode(line)
            if item.reason == "compiler-artifact" and item.profile.test and type(item.executable) == "string" then
                assert(not artifact and item.target.name == "wreckshop-dotnet-pack" and
                       #item.target.kind == 1 and item.target.kind[1] == "bin" and #item.features == 0,
                       "wrong packer artifact or features")
                assert(canonical(item.target.src_path, ctx.root) ==
                       canonical("tools/addons/dotnet/pack/src/main.rs", ctx.root), "wrong packer source")
                artifact = canonical(item.executable, ctx.root)
            end
        elseif line:match("^running ") then
            assert(not announced and line == "running " .. count .. (count == 1 and " test" or " tests"), line)
            announced = true
        elseif line:match("^test result:") then
            local n, skipped = line:match("^test result: ok%. (%d+) passed; 0 failed; 0 ignored; 0 measured; (%d+) filtered out; finished in [%d%.]+s$")
            assert(announced and passed == count and tonumber(n) == count and tonumber(skipped) == 32 - count, line)
            terminal = true
        else
            local name = line:match("^test ([%w_:]+) %.%.%. ok$")
            assert(announced and name and wanted[name], "wrong, skipped or repeated test: " .. line)
            wanted[name], passed = nil, passed + 1
        end
    end
    assert(terminal and artifact and running == artifact, "missing or mismatched packer execution")
    local debug = path.join(output, target, "debug")
    local relative = path.relative(artifact, debug):gsub("\\", "/")
    local leaf = relative:match("^deps/([^/]+)$") or relative:match("^build/wreckshop%-dotnet%-pack/%x+/out/([^/]+)$")
    local unit, suffix = (leaf or ""):match("^wreckshop_dotnet_pack%-(%x+)(.*)$")
    assert(unit and #unit == 16 and suffix == env.exe_suffix and os.isfile(artifact) and os.filesize(artifact) > 0,
           "invalid packer test binary: " .. artifact)
    return {binary = relative, sha256 = assert(hash.sha256(artifact)), target = target, passed = passed,
            target_dir = target_dir,
            filtered = 32 - count, tests = selected,
            stdout_sha256 = env.files.digest(stdout), stderr_sha256 = env.files.digest(stderr)}
end

local function check_case(ctx, row, spec, expected, before)
    local case_path = "tools/tests/suites/build-dotnet-pack/" .. row.file
    assert(hash.sha256(path.join(ctx.root, case_path)):upper() == before[case_path],
           "stale packer case " .. row.id)
    assert(spec.schema == 1 and spec.id == row.id and spec.native == expected.name and
           spec.source == "tools/addons/dotnet/pack/src/" .. expected.source,
           "wrong packer selector or source for " .. row.id)
end

function run(ctx)
    local suite = import("tools.pipeline.domains.build.suite", {rootdir = ctx.root, anonymous = true})
    local data = import("tools.pipeline.core.data", {rootdir = ctx.root, anonymous = true})
    local json = import("core.base.json")
    assert(ctx.offline and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
           "the packer uses the primary offline workspace")
    local backend = import("build",{rootdir=path.join(ctx.root,"tools/pipeline/backends",ctx.host),anonymous=true})
    for key, value in pairs(ctx.inputs) do
        assert((key == "Offline" and value == true) or (key ~= "Git" and backend.platform_input(key,value)),
               "unexpected suite input " .. key)
    end
    assert(#names == 32 and #ctx.cases == (ctx.scope == "suite" and 32 or 1), "wrong packer selection count")
    local by_id, selected, seen, evidence = mapping(), {}, {}, nil
    local before = inputs(ctx)
    -- Cargo loads every workspace member manifest even for the selected package.
    for _, member in ipairs(workspace_members) do
        assert(before[member] == hash.sha256(path.join(ctx.root, member)):upper(),
               "missing or stale packer workspace member " .. member)
    end
    for _, row in ipairs(ctx.cases) do
        assert(not ctx.cancelled(), "cancelled before " .. row.id)
        local test = assert(by_id[row.id], row.id .. " [" .. row.file .. "] unknown packer selector")
        assert(not seen[row.id], "duplicate packer case " .. row.id)
        seen[row.id] = true
        local src = path.join(ctx.root, "tools/addons/dotnet/pack/src")
        local code = io.readfile(path.join(src, test.source))
        local owner = io.readfile(path.join(src, test.owner .. ".rs"))
        local _, attributes = code:gsub("#%[test%]", "")
        local include = 'include!("' .. test.source .. '");'
        local first = owner:find(include, 1, true)
        assert(first and not owner:find(include, first + 1, true) and attributes == 1 and
               code:match("#%[test%]%s+fn " .. test.leaf .. "%(%)%s*{"),
               row.id .. " [" .. test.source .. "] missing or duplicate test")
        assert(row.file == "cases/" .. row.id .. ".json", "wrong packer case file for " .. row.id)
        local file = path.join(ctx.suite_dir, row.file)
        assert(os.isfile(file) and not os.islink(file), "missing or linked packer case " .. row.id)
        check_case(ctx, row, data.read(file), test, before)
        table.insert(selected, test)
    end
    return suite.run(ctx, function(current, row, spec, case_dir)
        local expected = by_id[row.id]
        check_case(current, row, spec, expected, before)
        if not evidence then
            equal_files(before, inputs(current))
            evidence = execute(current, selected, current.work_dir)
            equal_files(before, inputs(current))
            evidence.input_sha256 = before
            io.writefile(path.join(current.work_dir, "native.json"), json.encode(evidence))
        end
        io.writefile(path.join(case_dir, "observed.json"), json.encode({name = expected.name, source = spec.source,
                     binary_sha256 = evidence.sha256}))
        return true
    end)
end
