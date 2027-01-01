local json = import("core.base.json", {anonymous = true})
local process = import("core.base.process", {anonymous = true})
local example = "game/shared/world/examples/world-probe.rs"
local expected = "game/shared/world/tests/expected/world.txt"

local function remember(state, file)
    local key = path.relative(file, state.ctx.work_dir)
    local artifacts = state.record.build.artifacts
    local digest = state.common.sha256(file)
    assert(not artifacts[key] or artifacts[key] == digest, "probe artifact changed " .. file)
    artifacts[key] = digest
    return digest
end

local function build_example(state)
    local ctx, common, tools = state.ctx, state.common, state.record.build
    local files = import("files", {rootdir = path.join(ctx.root, "tools/pipeline/domains/build"), anonymous = true})
    local output = path.join(ctx.root, ".data/build/native-tests", tools.triple, "world-probe")
    local filename = "world-probe" .. tools.suffix
    local copy = path.join(state.directory, filename)
    files.exclusive(path.join(output, "world.lock"), function ()
        local args = {"build", "--locked", "--offline", "--frozen", "-p", "wreckshop-world",
            "--example", "world-probe", "--target", tools.triple, "--target-dir", output,
            "--message-format=json", "--color", "never"}
        local text = common.checked(ctx, "cargo", args, "world-probe-build")
        local artifact, finished
        for _, line in ipairs(common.lines(text)) do
            local message = json.decode(line)
            assert(not finished, "unexpected output after Cargo completion")
            if message.reason == "build-finished" then
                assert(message.success == true, "probe build failed")
                finished = true
            elseif message.reason == "compiler-artifact" and type(message.executable) == "string" then
                assert(not artifact and message.target.name == "world-probe" and
                    table.concat(message.target.kind, ",") == "example" and
                    path.absolute(message.target.src_path, ctx.root) == path.join(ctx.root, example) and
                    message.profile.test == false, "unexpected world probe artifact")
                artifact = path.absolute(message.executable, ctx.root)
            end
        end
        assert(finished and artifact == path.join(output, tools.triple, "debug/examples", filename),
            "missing or displaced world probe")
        assert(not os.exists(copy) and not os.islink(copy), "existing probe copy")
        local digest = common.sha256(artifact)
        os.cp(artifact, copy)
        assert(remember(state, copy) == digest, "world probe copy differs")
    end)
    return copy
end

local function build_observer(state)
    local ctx, tools = state.ctx, state.record.build
    local source = path.join(ctx.root, "tools/pipeline/backends", ctx.host, "backlog-world.rs")
    local binary = path.join(state.directory, "observer" .. tools.suffix)
    assert(not os.exists(binary) and not os.islink(binary), "existing observer output")
    local flags = {"--edition", "2024", "--target", tools.triple, "--crate-name", "world_observer",
                   "-C", "linker=" .. tools.linker_path}
    flags = table.join(flags, state.backend.flags(), {source, "-o", binary})
    state.common.checked(ctx, "rustc", flags, "world-observer")
    remember(state, binary)
    return binary
end

-- Preserve stdout and stderr independently, including on failure. The
-- supervisor polls cancellation while the probe is blocked on stdin or jobs.
local function supervise(state, spec, dir, inspect)
    local ctx = state.ctx
    local argv = {state.probe, dir, path.join(path.directory(ctx.work_dir), "CANCEL"),
                  inspect and "inspect" or "report", tostring(spec.workers), spec.order}
    if spec.fault then table.insert(argv, spec.fault) end
    local out, err = path.join(dir, "observer.log"), path.join(dir, "observer.err")
    local env = {}
    for _, key in ipairs(state.backend.variables()) do
        if os.getenv(key) then table.insert(env, key .. "=" .. os.getenv(key)) end
    end
    local binary, observer = remember(state, state.probe), remember(state, state.observer)
    assert(not ctx.cancelled(), "cancelled before world probe")
    state.common.write_json(path.join(dir, "observer-command.json"), {
        argv_sha256 = state.common.digest(table.concat(argv, "\0")), executable_sha256 = observer,
        probe_sha256 = binary, source = example, host = ctx.host, target = ctx.target
    })
    local build = import("tools.pipeline.domains.build.process", {rootdir = ctx.root, anonymous = true})
    local handle = process.openv(state.observer, argv, {curdir = dir, stdout = out, stderr = err, envs = env})
    local function wait(timeout)
        return build.guarded(ctx.host, function() return handle:wait(timeout) end)
    end
    local done, status, failure
    try {
        function ()
            local deadline = os.mclock() + (spec.fault == "--hang" and 12000 or 42000)
            repeat
                done, status = wait(50)
                assert(done >= 0, "observer wait failed")
                assert(not ctx.cancelled(), "world observer cancelled")
                assert(os.mclock() < deadline, "observer deadline exceeded")
            until done == 1
            assert(status == 0, "world observer failed, see " .. err)
        end,
        catch {function (reason) failure = tostring(reason) end},
        finally {function ()
            if done ~= 1 then
                io.writefile(path.join(dir, "cancel"), "stop\n")
                done, status = wait(6000)
                if done ~= 1 then
                    -- On Unix the probe also carries its own 40s deadline.
                    -- Keep the group owner alive through that deadline.
                    if not state.backend.kill_on_close() then done, status = wait(42000) end
                    if done ~= 1 then
                        handle:kill()
                        done, status = wait(5000)
                        failure = "Observer required forced cleanup. Probe shutdown unconfirmed."
                    end
                end
            end
            if done == 1 then build.guarded(ctx.host, function() return handle:close() end) end
        end}
    }
    assert(done == 1, "world observer cleanup incomplete")
    if failure then raise("%s", failure) end
    local proof = {binary = binary, observer = observer, log = remember(state, out), stderr = remember(state, err),
                   command = remember(state, path.join(dir, "observer-command.json")),
                   stdout = remember(state, path.join(dir, "stdout.log")),
                   probe_stderr = remember(state, path.join(dir, "stderr.log")), modules = {}}
    local facts = state.common.lines(io.readfile(out, {encoding = "binary"}))
    proof.pid = tonumber((facts[1] or ""):match("^pid (%d+)$") or "0")
    assert(proof.pid > 0, "missing probe PID")
    proof.terminal = facts[#facts]
    for index = 2, #facts - 1 do
        local key, value = facts[index]:match("^(%S+) (.+)$")
        if key == "module" then table.insert(proof.modules, value)
        else
            assert((key == "children" or key == "window" or key == "display_socket") and proof[key] == nil,
                "invalid world observation " .. facts[index])
            proof[key] = value
        end
    end
    proof.lines = state.common.lines(io.readfile(path.join(dir, "stdout.log"), {encoding = "binary"}))
    return proof
end

local function launch(state, spec)
    local key = spec.workers .. "-" .. spec.order .. (spec.fault or "")
    if state.probes[key] then return state.probes[key] end
    if not state.probe then
        state.probe = build_example(state)
        state.observer = build_observer(state)
        state.expected = state.common.lines(io.readfile(path.join(state.ctx.root, expected), {encoding = "binary"}))
        assert(#state.expected > 0, "empty canonical world report")
    end
    local inspect = spec.code == "0A-M1" or (spec.code == "0A-P4" and state.ctx.scope == "suite")
    local dir = path.join(state.directory, "probe-" .. key)
    assert(not os.exists(dir) and not os.islink(dir), "reused probe directory")
    os.mkdir(dir)
    state.common.write_json(path.join(dir, "request.json"), {workers = spec.workers, order = spec.order,
        fault = spec.fault, inspect = inspect, result = "incomplete"})
    local proof = supervise(state, spec, dir, inspect)
    proof.run = path.filename(dir)
    state.probes[key] = proof
    return proof
end

local function isolation(state, proof)
    local display = state.backend.display()
    assert(proof.children == "0" and proof[display] == "false", "child, display or window isolation failed")
    local own, system = false, false
    for _, module in ipairs(proof.modules) do
        local kind = state.backend.image(module, state.probe)
        if kind == "probe" then own = true
        elseif kind == "system" then system = true
        else raise("unexpected module %s", module) end
    end
    assert(own and system, "missing process image or system modules")
end

local function difference(wanted, actual)
    for index = 1, math.max(#wanted, #actual) do
        if wanted[index] ~= actual[index] then return index, wanted[index], actual[index] end
    end
end

local function report(spec, proof)
    local data, tail = {}, {}
    local completed = false
    for _, line in ipairs(proof.lines) do
        if line:match("^completed ") then completed = true end
        table.insert(completed and tail or data, line)
    end
    local order = spec.order == "ascending" and "101 102 103 104 105 106 107 108" or "108 107 106 105 104 103 102 101"
    local n = spec.workers
    local ending = {"completed " .. order, "workers compute " .. n .. " jobs " .. n, "ready",
                    "stopped " .. n .. " of " .. n}
    assert(not difference(ending, tail), "wrong completion order, workers, ready marker or shutdown")
    return data
end

function check(state, spec)
    local proof = launch(state, spec)
    if spec.code == "0A-N4" then
        assert(proof.terminal == "timeout stopped" and proof.lines[#proof.lines] == "ordering",
               "negative control did not time out in ordering and stop")
        return proof
    end
    assert(proof.terminal == "ready stopped", "probe did not shut down normally")
    local actual = report(spec, proof)
    local line, wanted, got = difference(state.expected, actual)
    if spec.code == "0A-N1" then
        assert(line == 32 and wanted == "event moved 101" and got == "event moved 108",
               "completion-order negative did not fail at the first move")
        return proof
    end
    if line then raise("line %d: expected '%s', actual '%s'", line, tostring(wanted), tostring(got)) end
    if spec.code == "0A-M1" then
        isolation(state, proof)
    elseif spec.code == "0A-N2" then
        local wrong = {}
        for index, value in ipairs(state.expected) do wrong[index] = value end
        wrong[12] = wrong[12]:gsub("world 2 3 0", spec.mutation)
        line, wanted, got = difference(wrong, actual)
        assert(line == 12 and wanted == wrong[12] and got == state.expected[12], "wrong-pose control missed line 12")
    end
    return proof
end
