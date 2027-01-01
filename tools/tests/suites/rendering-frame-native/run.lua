-- Every registered ID and no other. The libtest filter is derived from the ID.
local case_ids = {
    "closed-manifests-require-agreed-format-before-reading-capture",
    "contact-denial-collection-is-read",
    "contact-denial-and-other-scopes-do-not-mix",
    "unknown-collection-mode-is-refused"
}
local crate = "tools/pipeline/domains/rendering/native"

local function harness_path(file, target, triple)
    local relative = path.relative(file, path.join(target, triple, "debug")):gsub("\\", "/")
    local build_hash, binary_hash = relative:match("^build/wreckshop%-rendering/(%x+)/out/wreckshop_rendering%-(%x+)%.exe$")
    assert(relative:match("^deps/wreckshop_rendering%-%x+%.exe$") or (build_hash and build_hash == binary_hash),
           "Native frame harness is outside its Cargo output layout")
    assert(os.isfile(file) and not os.islink(file), "Missing or linked native frame harness")
    local parent = path.directory(file)
    while parent ~= target do
        assert(os.isdir(parent) and not os.islink(parent), "Missing or linked native frame harness directory")
        local next_parent = path.directory(parent)
        assert(next_parent and #next_parent < #parent, "Native frame harness is outside its target")
        parent = next_parent
    end
    assert(os.isdir(target) and not os.islink(target), "Missing or linked native frame target")
end

function run(ctx)
    assert(ctx.name == "rendering-frame-native" and table.empty(ctx.inputs) and
           ctx.host == "windows" and ctx.target == "windows" and
           ctx.host_arch == "x86_64" and ctx.target_arch == "x86_64" and ctx.offline == true and
           not ctx.slot and not ctx.data_root and not os.getenv("WRECKSHOP_VALIDATION_SLOT"),
           "Expected the primary offline Windows x64 native frame control")
    local opts = {rootdir=ctx.root,anonymous=true}
    local data = import("tools.pipeline.core.data",opts)
    local suite = import("tools.pipeline.domains.launch.suite",opts)
    local declared = {}
    for _, id in ipairs(case_ids) do declared[id] = true end
    local rows = import("tools.pipeline.core.registry",opts).read(ctx.suite_dir).cases
    assert(#rows == #case_ids, "Missing or extra native frame case")
    for _, entry in ipairs(rows) do
        assert(declared[entry.id], "Unknown or duplicate native frame case " .. tostring(entry.id))
        declared[entry.id] = nil
    end
    -- All selected cases share one short Cargo target that this run created.
    local created
    return suite.run(ctx,#case_ids,function(ctx,row,spec,work)
        local filter = "frames::collection::tests::" .. row.id:gsub("%-","_")
        assert(spec.filter == filter and row.native_source == crate .. "/src/frames/collection.rs",
               "Unexpected native frame declaration")
        local env = import("tools.pipeline.core.build",opts).env(ctx)
        local cargo = import("tools.pipeline.domains.build.cargo",opts)
        local manifest = path.join(ctx.root,crate,"Cargo.toml")
        local main = path.join(ctx.root,crate,"src/main.rs")
        -- Keep Cargo short without moving the case's logs or sharing build outputs.
        local run = path.directory(ctx.work_dir)
        local selection = path.filename(ctx.work_dir):match("^([1-9]%d*)%-rendering%-frame%-native$")
        assert(selection and ctx.run_id == path.filename(run) and
               run == path.join(ctx.root, ".data", "validation", "verification", ctx.run_id) and
               work == path.join(ctx.work_dir, row.id) and os.isdir(run) and not os.islink(run),
               "Wrong native frame verification root")
        local target = path.join(run, "f" .. selection)
        assert(created == target or (not os.exists(target) and not os.islink(target)),
               "Existing or linked native frame target")
        created = target
        local argv = {"test","--offline","--locked","--frozen","--color","never","--manifest-path",manifest,
            "--target",env.target_triple,"--target-dir",target,"--message-format=json","--bin","wreckshop-rendering",
            "--",filter,"--exact","--test-threads=1"}
        local stdout,stderr = cargo.invoke(ctx,env,argv,{timeout=180000,curdir=ctx.root,
            stdout=path.join(work,"cargo.stdout"),stderr=path.join(work,"cargo.stderr")})
        local harness,compiled,passed,summary
        for line in stdout:gmatch("[^\r\n]+") do
            if line:sub(1,1) == "{" then
                local event = data.decode(line,"native frame Cargo event")
                if event.reason == "compiler-artifact" and type(event.executable) == "string" then
                    assert(not harness and event.target.name == "wreckshop-rendering" and event.profile.test == true and
                           table.concat(event.target.kind,",") == "bin" and path.absolute(event.target.src_path) == main and
                           path.absolute(event.manifest_path) == manifest, "Unexpected native frame test harness")
                    harness = path.absolute(event.executable)
                    harness_path(harness,target,env.target_triple)
                elseif event.reason == "build-finished" then
                    assert(not compiled and event.success == true, "Native frame test compilation failed")
                    compiled = true
                end
            elseif line:match("^test .+ %.%.%. ") then
                assert(not passed and line == "test " .. filter .. " ... ok", "Unexpected native frame test result")
                passed = true
            elseif line:match("^test result:") then
                assert(not summary and line:match("^test result: ok%. 1 passed; 0 failed; 0 ignored; 0 measured; %d+ filtered out;"),
                       "Expected one passing native frame test")
                summary = true
            end
        end
        assert(harness and compiled and passed and summary and not ctx.cancelled(), "Incomplete native frame proof")
        return {result="pass",filter=filter,exitCode=0,executed=1,arguments=argv,
                harnessSha256=env.files.file_hash(harness),stdoutSha256=env.files.digest(stdout),
                stderrSha256=env.files.digest(stderr)}
    end)
end
