-- Synthetic evidence only. Invoke the actual native-abi readers and case modules.
local base = path.join(os.scriptdir(), "../../..")
local tools = import("domains.backlog.common", {rootdir=base, anonymous=true})
local reader = import("domains.backlog.abi_evidence", {rootdir=base, anonymous=true})
local native = import("domains.backlog.abi", {rootdir=base, anonymous=true})
local harness = import("domains.backlog.abi_cargo", {rootdir=base, anonymous=true})
local json = import("core.base.json", {anonymous=true})
local f = import("fixture", {rootdir=os.scriptdir(), anonymous=true})

local function behavior(ctx, name)
    return import(name, {rootdir=path.join(ctx.root, "tools/tests/suites/native-abi/cases"), anonymous=true, nocache=true})
end

function refuses(action, message)
    local diagnostic
    try {
        function() action() end,
        catch {function(err) diagnostic = tostring(err) end}
    }
    assert(diagnostic and diagnostic:find(message, 1, true), "expected " .. message .. ", observed " .. tostring(diagnostic))
    return true
end

function lines()
    local expected = {}
    for i=1,16 do table.insert(expected, "V" .. i) end
    for i=1,35 do table.insert(expected, "R" .. i) end
    return {"CASES " .. table.concat(expected, " "), "16 accepted, 35 refused, 35 recovered",
            "PASS  ABI v2 movement, permissions, malformed inputs and recovery"}
end

function guests(ctx, dir, changes)
    changes = changes or {}
    local inventory = f.load(ctx)
    local matrix = {run=hash.uuid4(), work_dir=dir, started=os.time(), worker_sha256=tools.digest("synthetic-worker"),
                    suite="native-abi", host=ctx.host, target=ctx.target, arch=ctx.target_arch, guests={}}
    for _, package in ipairs(inventory.Packages) do
        if package.State == "current" and changes.omit ~= package.Id then
            local id, language = package.Id, package.Language
            local profile = ({luau="luau", csharp="dotnet"})[language] or "direct"
            local work = path.join(dir, language .. "-shared-abi-v2")
            local logs = path.join(dir, "native-logs", "worker-" .. language)
            local payload = path.join(work, ({luau="addon.luac", csharp="addon.wrkd"})[language] or "addon.wasm")
            local module = path.join(work, ({luau="luau.wasm", csharp="managed/dotnet.wasm"})[language] or "addon.wasm")
            local log = path.join(logs, "stdout.log")
            f.write(payload, id)
            if module ~= payload then f.write(module, profile) end
            local output = lines()
            if changes.edit and changes.id == id then changes.edit(output) end
            f.write(log, table.concat(output, "\n") .. "\n")
            f.write(path.join(logs, "stderr.log"), "")
            tools.write_json(path.join(logs, "exit.json"), {started=true, status=0, timed_out=false})
            local child = {schema=1, run=matrix.run, started=matrix.started, finished=os.time(), addon=id, language=language,
                profile=profile, source=package.Path .. "/tests/validation.toml", entered=true, result="pass", log=log,
                suite=matrix.suite, scope="suite", host=matrix.host, target=matrix.target, arch=matrix.arch,
                exit_code=0, expected=51, executed=51, passed=51, artifact=payload, module=module,
                inputs_sha256=tools.sha256(path.join(ctx.root, package.Path, "tests/validation.toml")),
                log_sha256=tools.sha256(log), worker_sha256=matrix.worker_sha256,
                module_sha256=tools.sha256(module), artifact_sha256=tools.sha256(payload)}
            child.started = os.time()
            child.finished = child.started
            if changes.fail == id then child.result = "fail" end
            local row = {}
            for key, value in pairs(child) do row[key] = value end
            if id == "movement-c" then
                if changes.swap then child.addon = "movement-zig" end
                if changes.stale then child.run = "previous" end
                if changes.time then child.started, row.started = matrix.started - 1, matrix.started - 1 end
                if changes.start then row.entered, child.entered = false, false end
                if changes.bytes then f.write(payload, "changed") end
                if changes.log then f.write(log, "changed") end
            end
            row.receipt = path.join(work, "result.json")
            tools.write_json(row.receipt, child)
            row.receipt_sha256 = tools.sha256(row.receipt)
            table.insert(matrix.guests, row)
            if changes.repeated and id == "movement-c" then table.insert(matrix.guests, row) end
        end
    end
    return matrix
end

function verify(ctx, matrix)
    local ids, expected = {}, {}
    for _, item in ipairs(f.load(ctx).Packages) do
        if item.State == "current" then table.insert(expected, item.Id) end
    end
    for _, row in ipairs(matrix.guests) do table.insert(ids, row.addon) end
    f.expect(f.compare(expected, ids), {})
    assert(behavior(ctx, "guest-inventory").check(matrix))
    local counts = {guests = 0, executed = 0, passed = 0}
    for index, row in ipairs(matrix.guests) do
        local output = reader.guest(tools, matrix, row, index)
        assert(row.started >= matrix.started and row.worker_sha256 == matrix.worker_sha256,
               "Unbound ABI start or worker for " .. row.addon)
        assert(tools.sha256(row.receipt) == row.receipt_sha256, "changed child receipt " .. row.addon)
        local child = tools.read_json(row.receipt)
        assert(child.addon == row.addon, "ABI child differs for " .. row.addon .. " addon")
        assert(child.run == matrix.run, "child run differs for " .. row.addon)
        assert(child.started >= matrix.started and child.finished >= child.started and child.finished <= os.time(),
               "child time differs for " .. row.addon)
        assert(tools.sha256(row.artifact) == row.artifact_sha256 and tools.sha256(row.module) == row.module_sha256,
               "Missing or changed ABI producer bytes for " .. row.addon)
        assert(native.check_guest(output))
        local count = 0
        for _ in output[1]:gmatch("[VR]%d+") do count = count + 1 end
        counts.guests, counts.executed = counts.guests + 1, counts.executed + count
        counts.passed = counts.passed + count
    end
    return counts
end

function wire(ctx, dir, id, old, new, finding)
    local matrix = guests(ctx, dir, {id=id, edit=function(output)
        local first, last = output[1]:find(old, 1, true)
        assert(first, "missing wire edit " .. old)
        output[1] = output[1]:sub(1, first - 1) .. new .. output[1]:sub(last + 1)
    end})
    local row, index
    for i, item in ipairs(matrix.guests) do if item.addon == id then row, index = item, i end end
    local raw = reader.guest(tools, matrix, assert(row), index)
    local actual, expected = {}, {}
    for key in raw[1]:gmatch("[VR]%d+") do table.insert(actual, key) end
    for key in lines()[1]:gmatch("[VR]%d+") do table.insert(expected, key) end
    if finding then f.expect(f.compare(expected, actual), {"results: " .. finding})
    else
        f.expect(f.compare(expected, actual), {})
        assert(actual[20] == "R5" and actual[21] == "R4", "wrong wire order mutation")
    end
    return refuses(function() verify(ctx, matrix) end, "ABI guest case names or order differ")
end

-- Build Cargo's two captured streams and actual on-disk artifact bytes, without compiling.
function worker_fixture(ctx, work)
    local env = {target_triple="fixture", exe_suffix=assert(ctx.host_exe_suffix, "missing host executable suffix")}
    local target = path.join(work, ".data/build/native-tests", env.target_triple, "abi-cargo")
    env.rust = path.join(work, "fixture-rust")
    env.cargo = path.join(env.rust, "cargo" .. env.exe_suffix)
    env.linker = path.join(env.rust, "linker" .. env.exe_suffix)
    f.write(env.cargo, "fixture Cargo")
    f.write(env.linker, "fixture linker")
    f.write(path.join(env.rust, ".record"), "fixture SDK")
    local saved = {target=env.target_triple, exit_code=0, stdout="", stderr="", run=hash.uuid4(),
        argv={"test","--locked","--offline","--frozen","-p","wreckshop-worker","--color","never","--target",env.target_triple,
              "--target-dir",target,"--message-format=json","--","--format","pretty"}}
    local streams = path.join(work, "native-logs", "abi-worker-tests")
    local now, hashes = os.time(), {}
    local function record(name, values)
        local file = path.join(streams, name)
        tools.write_json(file, values)
        table.insert(hashes, tools.sha256(file))
    end
    record("command.json", {program=path.filename(env.cargo), executable_sha256=tools.sha256(env.cargo),
        argv_sha256=tools.digest(table.concat(saved.argv, "\0")), sdk="rust", sdk_sha256=tools.sha256(path.join(env.rust,".record")),
        linker=path.filename(env.linker), linker_sha256=tools.sha256(env.linker)})
    record("started.json", {started=true, start_time=now})
    record("exit.json", {started=true, start_time=now, finished=now, exit_code=0, timed_out=false})
    saved.process_sha256 = tools.digest(table.concat(hashes, "\n"))
    local inventory = f.load(ctx)
    local blocks, stdout, stderr, rows = {}, {}, {}, {}
    for _, key in ipairs({"wreckshop_worker", "cli"}) do
        local main = key == "wreckshop_worker"
        local file = main and "src/main.rs" or "tests/cli.rs"
        local binary = path.join(target, env.target_triple, "debug/deps", key .. "-0123456789abcdef" .. env.exe_suffix)
        f.copy(path.join(ctx.root, "game/runtime/addon-worker", file), path.join(work, "game/runtime/addon-worker", file))
        f.write(binary, "fixture " .. key)
        table.insert(stderr, "     Running " .. (main and "unittests " or "") .. file .. " (" .. binary .. ")")
        table.insert(stdout, json.encode({reason="compiler-artifact", executable=binary, profile={test=true}, features=json.mark_as_array({}),
            target={name=main and "wreckshop-worker" or "cli", kind={main and "bin" or "test"},
                    src_path=path.join(work, "game/runtime/addon-worker", file)}}))
        local names = inventory.UnitTests[key]
        blocks[key] = {names=names}
        table.insert(rows, "running " .. #names .. (#names == 1 and " test" or " tests"))
        for _, name in ipairs(names) do table.insert(rows, "test " .. name .. " ... ok") end
        table.insert(rows, "test result: ok. " .. #names .. " passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.01s")
    end
    -- Cargo gives the integration test a separate non-test executable via
    -- CARGO_BIN_EXE_wreckshop-worker. It is never a third libtest harness.
    local image = path.join(target, env.target_triple, "debug", "wreckshop-worker" .. env.exe_suffix)
    f.write(image, "fixture CLI worker image")
    local artifact = json.encode({reason="compiler-artifact", executable=image, profile={test=false},
        features=json.mark_as_array({}), target={name="wreckshop-worker", kind={"bin"},
        src_path=path.join(work, "game/runtime/addon-worker/src/main.rs")}})
    table.insert(stdout, artifact)
    table.insert(stdout, json.encode({reason="build-finished", success=true}))
    saved.stdout = table.concat(f.append(stdout, rows), "\n") .. "\n"
    saved.stderr = table.concat(stderr, "\n") .. "\n"
    return {env=env, saved=saved, blocks=blocks, inventory=inventory, work=work, streams=streams, time=now,
            worker={path=image,sha256=tools.sha256(image),record=artifact}}
end

function read_workers(ctx, spec)
    local log = path.join(spec.work, "abi-cargo.json")
    tools.write_json(log, spec.saved)
    f.write(path.join(spec.streams, "stdout.log"), spec.saved.stdout)
    f.write(path.join(spec.streams, "stderr.log"), spec.saved.stderr)
    local matrix = {worker_log_sha256=tools.sha256(log), run=spec.saved.run, guests={[9]={finished=spec.time}}}
    return harness.read({root=spec.work, backlog_env=spec.env, cancelled=ctx.cancelled}, tools, log, matrix, spec.env)
end

function coverage(ctx, blocks, inventory)
    local expected = {wreckshop_worker=inventory.UnitTests.wreckshop_worker, cli=inventory.UnitTests.cli}
    assert(behavior(ctx, "worker-case-coverage").check(blocks, expected))
    local actual, wanted, seen = {}, {}, {}
    for _, key in ipairs(f.find(inventory.Suites, "worker-abi").Cases) do
        if not key:match("^[VR]%d+$") then table.insert(wanted, key) end
    end
    for binary in pairs(expected) do
        for _, name in ipairs(blocks[binary].names) do
            local code, tail = name:match("([^:]+)$"):match("^([a-z]%d+)_(.*)$")
            if code and not tail:match("^control_") and not seen[code] then
                seen[code] = true
                table.insert(actual, code:upper())
            end
        end
    end
    f.expect(f.compare(wanted, actual), {})
    return #actual
end

function units(ctx, blocks)
    return behavior(ctx, "worker-unit-tests").check(blocks)
end
