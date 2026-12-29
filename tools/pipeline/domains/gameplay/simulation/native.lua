-- A suite builds at most one std-only binary and one libtest harness under its fresh run directory.
local crate = "tools/tests/multiplayer/simulator"
local package_name = "wreckshop-test-simulator"

local function canonical(value, root)
    return (path.absolute(value, root):gsub("\\", "/"))
end

local function artifact(output, ctx, state, units, data)
    local executable, finished
    for line in output:gmatch("[^\r\n]+") do
        assert(not finished, "unexpected Cargo output after build-finished")
        local row = data.decode(line, "simulator Cargo record")
        if row.reason == "compiler-artifact" then
            assert(not executable and row.target.name == package_name and #row.target.kind == 1 and
                   row.target.kind[1] == "bin" and row.profile.test == units and #row.features == 0 and
                   type(row.executable) == "string", "unexpected simulator compiler artifact")
            assert(canonical(row.target.src_path, ctx.root) == canonical(crate .. "/main.rs", ctx.root) and
                   canonical(row.manifest_path, ctx.root) == canonical(crate .. "/Cargo.toml", ctx.root),
                   "wrong simulator crate or source")
            executable = canonical(row.executable, ctx.root)
        elseif row.reason == "build-finished" then
            assert(row.success == true, "Cargo did not finish successfully")
            finished = true
        else
            assert(row.reason == "compiler-message", "unexpected simulator build record")
        end
    end
    assert(finished and executable, "missing simulator build result")
    local debug = path.join(state.target_dir, state.triple, "debug")
    local relative = path.relative(executable, debug):gsub("\\", "/")
    if units then
        local stem, suffix = relative:match("^deps/(wreckshop_test_simulator%-%x+)(.*)$")
        assert(stem and suffix == state.suffix, "wrong simulator harness output " .. relative)
    else
        assert(relative == package_name .. state.suffix, "wrong simulator command output " .. relative)
    end
    return executable
end

local function prepare(ctx, state, common)
    assert(ctx.offline and not os.getenv("WRECKSHOP_VALIDATION_SLOT") and
           not os.getenv("WRECKSHOP_FIXTURE_TASK") and not os.getenv("WRECKSHOP_FIXTURE_RUN"),
           "simulator requires the primary offline workspace")
    local core = path.join(ctx.root, "tools/pipeline/core")
    local platform = import("platform", {rootdir = core, anonymous = true})
    local descriptor = platform.resolve(ctx.root, ctx.host, ctx.target, ctx.host_arch, ctx.target_arch)
    assert(descriptor.can_execute, "cannot execute this simulator target on the selected host")
    local build = import("build", {rootdir = core, anonymous = true})
    local env = build.env(ctx)
    state.triple = assert(env.target_triple, "missing native Rust target")
    state.suffix = descriptor.exe_suffix
    state.tools = {compiler = assert(env.rustc), linker = assert(env.linker)}
    state.tool_pins = {compiler = common.digest(state.tools.compiler), linker = common.digest(state.tools.linker)}
    state.envs = env.envs
    state.version = assert(env.version, "missing reviewed Rust version")
    state.dir = path.join(ctx.work_dir, "native")
    state.target_dir = path.join(state.dir, "target")
    assert(not os.exists(state.dir), "simulator work directory is not fresh")
    os.mkdir(state.dir)
    state.build, state.images, state.commands = build, {}, {}
end

local function image(ctx, state, units, data, common)
    if not state.images then prepare(ctx, state, common) end
    local role = units and "harness" or "cli"
    if not state.images[role] then
        local args = {units and "test" or "build", "--offline", "--locked", "--color", "never",
                      "--manifest-path", path.join(ctx.root, crate, "Cargo.toml"),
                      "--target", state.triple, "--target-dir", state.target_dir, "--message-format=json",
                      "--bin", package_name}
        if units then table.insert(args, "--no-run") end
        assert(not ctx.cancelled(), "cancelled before simulator build")
        local stdout, stderr = state.build.cargo(ctx, args, {curdir = ctx.root})
        assert(type(stdout) == "string" and type(stderr) == "string", "missing simulator compiler streams")
        io.writefile(path.join(state.dir, role .. "-build.jsonl"), stdout, {encoding = "binary"})
        io.writefile(path.join(state.dir, role .. "-build.stderr"), stderr, {encoding = "binary"})
        local executable = artifact(stdout, ctx, state, units, data)
        -- The shared Cargo route admits the installed toolchain. Retain its actual host identity too.
        if not state.identity then
            assert(not ctx.cancelled() and common.digest(state.tools.compiler) == state.tool_pins.compiler,
                   "cancelled or compiler changed during simulator build")
            local version, diagnostics = os.iorunv(state.tools.compiler, {"-vV"}, {curdir = state.dir, envs = state.envs})
            assert(type(version) == "string" and (not diagnostics or diagnostics == ""), "missing clean Rust identity")
            local host, release
            for line in version:gmatch("[^\r\n]+") do
                host = line:match("^host: (.+)$") or host
                release = line:match("^release: (.+)$") or release
            end
            assert(host == state.triple and release == state.version, "simulator compiler host or release differs")
            state.identity = version
            io.writefile(path.join(state.dir, "rustc-version.txt"), version, {encoding = "binary"})
        end
        local record = {sha256 = common.digest(executable), target = state.triple,
                        toolSha256 = state.tool_pins, rustVersion = state.version,
                        executable = path.relative(executable, ctx.work_dir):gsub("\\", "/")}
        data.write(path.join(state.dir, role .. "-build.json"), record)
        state.images[role] = {path = executable, record = record}
    end
    return state.images[role]
end

function capture(ctx, state, command, selector, data, common)
    local units = command == "units"
    assert(units or command == "identity" or command == "self-test" or command == "unsupported",
           "unsupported simulator check")
    local binary = image(ctx, state, units, data, common)
    assert(common.digest(binary.path) == binary.record.sha256, "simulator artifact changed after compilation")
    local out = path.join(state.dir, command .. ".stdout")
    local err = path.join(state.dir, command .. ".stderr")
    if not state.commands[command] then
        local args = units and {"--color", "never", "--test-threads=1"} or {command}
        if selector then
            assert(units and ctx.scope == "case", "unexpected native filter")
            table.insert(args, "--exact")
            table.insert(args, selector)
        end
        assert(not ctx.cancelled() and not os.exists(out) and not os.exists(err),
               "cancelled or reused simulator command output")
        local code = os.execv(binary.path, args, {try = true, curdir = state.dir, envs = state.envs,
                                                  stdout = out, stderr = err})
        local record = {binary = binary.record, arguments = args, exitCode = code,
                        stdoutSha256 = common.digest(out), stderrSha256 = common.digest(err)}
        data.write(path.join(state.dir, command .. ".json"), record)
        state.commands[command] = record
    end
    local record = state.commands[command]
    local bytes = io.readfile(out, {encoding = "binary"})
    local diagnostics = io.readfile(err, {encoding = "binary"})
    assert(record.stdoutSha256 == common.digest(out) and record.stderrSha256 == common.digest(err) and
           binary.record.sha256 == common.digest(binary.path), "simulator evidence or image changed")
    assert(record.exitCode == (command == "unsupported" and 2 or 0), "unexpected simulator exit " .. tostring(record.exitCode))
    assert(command == "unsupported" or diagnostics == "", "unexpected simulator diagnostics")
    return bytes, record
end

function finish(state, common)
    for role, file in pairs(state.tools) do
        assert(state.tool_pins[role] == common.digest(file), role .. " changed during simulator observation")
    end
    for role, image in pairs(state.images) do
        assert(image.record.sha256 == common.digest(image.path), "changed simulator " .. role)
    end
    for name, record in pairs(state.commands) do
        assert(record.stdoutSha256 == common.digest(path.join(state.dir, name .. ".stdout")) and
               record.stderrSha256 == common.digest(path.join(state.dir, name .. ".stderr")),
               "changed simulator streams for " .. name)
    end
end
