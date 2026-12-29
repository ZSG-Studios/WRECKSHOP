-- Cargo prints harness paths to stderr and compiler records plus libtest
-- results to stdout. Keep the two original streams together for replay.
local targets = {
    wreckshop_worker = {name = "wreckshop-worker", kind = "bin", source = "src/main.rs", count = 81},
    cli = {name = "cli", kind = "test", source = "tests/cli.rs", count = 1}
}
local package_dir = "game/runtime/addon-worker"

local function output(ctx, triple)
    return path.join(ctx.root, ".data/build/native-tests", triple, "abi-cargo")
end

local function command(ctx, target)
    return {"test", "--locked", "--offline", "--frozen", "-p", "wreckshop-worker", "--color", "never",
            "--target", target, "--target-dir", output(ctx, target), "--message-format=json", "--", "--format", "pretty"}
end

function platform(ctx, tools)
    local suffix = tools.host(ctx).exe_suffix
    local env = tools.build_env(ctx)
    local triple = assert(env.target_triple, "No ABI worker target")
    local compiler = assert(env.rustc, "Missing ABI compiler")
    assert(tools.program(ctx, "rustc") == compiler, "ABI compiler differs from the recorded Rust SDK")
    local linker = assert(env.linker, "Missing ABI linker")
    local linker_sha256 = tools.sha256(linker)
    if linker ~= env.lld then
        assert(linker_sha256 == env.linker_hash, "ABI system linker differs from its pin")
    end
    local worker = path.join(ctx.root, ".data/build/native-tests", triple, "abi-worker", triple,
                             "debug", "wreckshop-worker" .. suffix)
    return {target_triple = triple, exe_suffix = suffix, compiler = compiler, linker = linker, lld = env.lld, worker = worker,
            compiler_sha256 = tools.sha256(compiler), linker_sha256 = linker_sha256}
end

local function process_record(ctx, tools, log, argv, matrix)
    local env = tools.build_env(ctx)
    local dir = path.join(path.directory(log), "native-logs", "abi-worker-tests")
    assert(not os.islink(dir) and not os.islink(path.directory(dir)), "Linked ABI Cargo evidence")
    local hashes = {}
    local function read(name)
        local file = path.join(dir, name)
        local hash = tools.sha256(file)
        local record = tools.read_json(file)
        assert(tools.sha256(file) == hash, "ABI Cargo process record changed while reading")
        table.insert(hashes, hash)
        return record
    end
    local info, start, exit = read("command.json"), read("started.json"), read("exit.json")
    assert(info.program == path.filename(env.cargo) and info.executable_sha256 == tools.sha256(env.cargo) and
           info.argv_sha256 == tools.digest(table.concat(argv, "\0")) and info.sdk == "rust" and
           info.sdk_sha256 == tools.sha256(path.join(env.rust, ".record")) and
           info.linker == path.filename(env.linker) and info.linker_sha256 == tools.sha256(env.linker),
           "Original ABI Cargo command, toolchain or linker differs")
    assert(start.started == true and exit.started == true and start.start_time == exit.start_time and
           exit.exit_code == 0 and exit.timed_out == false and not exit.interrupted and
           start.start_time >= matrix.guests[9].finished and exit.finished >= start.start_time and
           exit.finished <= (matrix.finished or os.time()), "Incomplete ABI Cargo process evidence")
    return tools.digest(table.concat(hashes, "\n"))
end

function collect(ctx, tools, log, env, matrix)
    local argv = command(ctx, env.target_triple)
    assert(not ctx.cancelled(), "ABI cancelled before Cargo")
    local stdout, stderr = tools.checked(ctx, "cargo", argv, "abi-worker-tests")
    assert(type(stdout) == "string" and type(stderr) == "string", "ABI needs both original Cargo streams")
    local process_sha256 = process_record(ctx, tools, log, argv, matrix)
    tools.write_json(log, {argv = argv, target = env.target_triple, stdout = stdout, stderr = stderr,
                           exit_code = 0, run = matrix.run, process_sha256 = process_sha256})
    return tools.sha256(log)
end

local function harnesses(ctx, tools, stream, env)
    local list, by_name = {}, {}
    for _, line in ipairs(tools.lines(stream)) do
        assert(not line:match("^%s*Doc%-tests%s") and not line:match("^test ") and not line:match("^running "),
               "Unexpected ABI Cargo output: " .. line)
        if line:match("^%s*Running%s") then
            local source, executable = line:match("^%s*Running (.+) %((.+)%)%s*$")
            assert(executable, "Malformed Cargo harness: " .. line)
            source = source:gsub("\\", "/")
            local binary, key, ext = path.filename(executable):match("^([%w_]+)%-(%x+)(.*)$")
            local target = assert(targets[binary], "Foreign ABI harness: " .. line)
            assert(not by_name[binary] and #key == 16 and ext == env.exe_suffix, "Duplicate or wrong ABI binary: " .. line)
            local prefix = target.kind == "bin" and "unittests " or ""
            assert(source == prefix .. package_dir .. "/" .. target.source or source == prefix .. target.source,
                   "Unexpected ABI source: " .. source)
            local block = {binary = binary, executable = path.absolute(executable, ctx.root), names = {}}
            local debug = path.join(output(ctx, env.target_triple), env.target_triple, "debug")
            local relative = path.relative(block.executable, debug):gsub("\\", "/")
            local leaf = path.filename(block.executable)
            assert(relative == "deps/" .. leaf or relative == "build/wreckshop-worker/" .. key .. "/out/" .. leaf,
                   "ABI executable outside the selected Cargo target")
            by_name[binary] = block
            table.insert(list, block)
        end
    end
    assert(#list == 2 and by_name.wreckshop_worker and by_name.cli, "Expected worker and cli Cargo harnesses")
    return list, by_name
end

local function artifact(ctx, tools, blocks, message)
    if message.reason ~= "compiler-artifact" or message.profile.test ~= true or
       type(message.executable) ~= "string" then return end
    local binary = message.target.name:gsub("%-", "_")
    local spec = assert(targets[binary], "Unexpected Cargo artifact " .. binary)
    local block = blocks[binary]
    assert(not block.sha256 and #message.features == 0 and message.target.name == spec.name and #message.target.kind == 1 and
           message.target.kind[1] == spec.kind and
           path.absolute(message.target.src_path, ctx.root) == path.join(ctx.root, package_dir, spec.source) and
           path.absolute(message.executable, ctx.root) == block.executable, "Wrong ABI artifact for " .. binary)
    assert(os.isfile(block.executable) and os.filesize(block.executable) > 0, "Missing ABI binary " .. binary)
    block.sha256 = tools.sha256(block.executable)
end

function read(ctx, tools, log, matrix, env)
    local digest = matrix.worker_log_sha256
    assert(tools.sha256(log) == digest, "The original ABI Cargo log differs")
    local saved = tools.read_json(log)
    assert(tools.sha256(log) == digest and saved.target == env.target_triple and saved.exit_code == 0 and
           type(saved.stdout) == "string" and type(saved.stderr) == "string", "Invalid ABI Cargo evidence")
    local streams = path.join(path.directory(log), "native-logs", "abi-worker-tests")
    assert(tools.sha256(path.join(streams, "stdout.log")) == tools.digest(saved.stdout) and
           tools.sha256(path.join(streams, "stderr.log")) == tools.digest(saved.stderr),
           "Retained ABI Cargo streams differ from the original log")
    local argv = command(ctx, env.target_triple)
    local bound = tools.build_env(ctx)
    assert(bound.target_triple == env.target_triple and bound.exe_suffix == env.exe_suffix,
           "Unbound ABI Cargo target")
    assert(saved.run == matrix.run and saved.process_sha256 == process_record(ctx, tools, log, argv, matrix),
           "Unbound ABI Cargo process")
    assert(#saved.argv == #argv, "Wrong ABI Cargo arguments")
    for i, arg in ipairs(argv) do assert(saved.argv[i] == arg, "Wrong ABI Cargo argument " .. i) end
    local json = import("core.base.json", {anonymous = true})
    local list, blocks = harnesses(ctx, tools, saved.stderr, env)
    local built, active, finished = false, nil, 0
    for _, line in ipairs(tools.lines(saved.stdout)) do
        if line:find("%S") then
            if not built and line:sub(1, 1) == "{" then
                local msg = json.decode(line)
                if msg.reason == "build-finished" then
                    assert(msg.success == true, "ABI worker build did not complete")
                    built = true
                else
                    blocks.cli.worker = tools.cli_worker(ctx, msg, output(ctx, env.target_triple),
                                                         env.target_triple, blocks.cli.worker, env.exe_suffix)
                    artifact(ctx, tools, blocks, msg)
                end
            elseif not active then
                active = assert(list[finished + 1], "Unexpected extra ABI test output: " .. line)
                local count = targets[active.binary].count
                assert(built and active.sha256 and line == "running " .. count .. (count == 1 and " test" or " tests"),
                       "Missing artifact or wrong test count for " .. active.binary .. ": " .. line)
            elseif line:match("^test result:") then
                local n, elapsed = line:match("^test result: ok%. (%d+) passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in ([%d%.]+)s$")
                assert(n and tonumber(elapsed) and tonumber(n) == targets[active.binary].count and
                       tonumber(n) == #active.names, "ABI libtest summary differs: " .. line)
                active, finished = nil, finished + 1
            else
                local name = assert(line:match("^test ([%w_:]+) %.%.%. ok$"), "Unexpected ABI test outcome: " .. line)
                table.insert(active.names, name)
            end
        end
    end
    assert(built and not active and finished == 2, "Incomplete ABI Cargo output")
    assert(blocks.cli.worker, "Missing normal wreckshop-worker executable for CLI evidence")
    return blocks
end
