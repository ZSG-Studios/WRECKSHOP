-- Xmake runs the matrix once. Focused selectors only consume closed evidence.
local ids = {"guest-inventory", "guest-wire-order", "guest-recovery-totals", "guest-terminal",
             "worker-unit-tests", "worker-case-coverage"}

local function behavior(root, id)
    return import(id, {rootdir = path.join(root, "tools/tests/suites/native-abi/cases"),
                       anonymous = true, nocache = true})
end

-- Shared by the guest producer before any successful child receipt is written.
function check_guest(lines)
    assert(type(lines) == "table", "Missing ABI worker output")
    for i = 2, 4 do assert(behavior(os.projectdir(), ids[i]).check(lines) == true, ids[i]) end
    return true
end

-- Match the frozen ABI order independently of the guest or Cargo output.
local function declarations(ctx, tools)
    local reference = tools.read_json(path.join(ctx.root, "tools/tests/expected.json"))
    local catalog = tools.read_json(path.join(ctx.root, "tools/pipeline/domains/build/catalog.json"))
    local wire = behavior(ctx.root, "guest-wire-order").ids()
    local native = behavior(ctx.root, "worker-case-coverage").ids()
    local suite
    for _, item in ipairs(reference.Suites) do
        if item.Id == "worker-abi" then
            assert(not suite, "Repeated worker-abi inventory")
            suite = item
        end
    end
    assert(suite and suite.Check == "0B-REF" and suite.State == "current" and suite.Runner == "worker" and
           #suite.Cases == 86 and #wire == 51 and #native == 35 and catalog.schema == 1 and #catalog.wire == 51,
           "Missing or incomplete worker-abi inventory")
    for i, id in ipairs(wire) do
        assert(suite.Cases[i] == id and catalog.wire[i] == id, "Wrong wire case at " .. i .. ": expected " .. id)
    end
    for i, id in ipairs(native) do
        assert(suite.Cases[#wire + i] == id, "Wrong native case at " .. i .. ": expected " .. id)
    end
end

local function selection(ctx, tools)
    assert(ctx.name == "native-abi" and ctx.suite_dir == path.join(ctx.root, "tools/tests/suites/native-abi"),
           "Wrong native-abi coordinator")
    assert((ctx.scope == "case" and #ctx.cases == 1) or (ctx.scope == "suite" and #ctx.cases == #ids),
           "Invalid native-abi selection")
    local manifest = tools.read_json(path.join(ctx.suite_dir, "suite.json"))
    assert(manifest.schema == 1 and manifest.name == ctx.name and manifest.coordinator == "run.lua" and
           #manifest.cases == #ids, "Expected six ABI cases")
    local declared = {}
    for i, id in ipairs(ids) do
        local row = manifest.cases[i]
        assert(row.id == id and row.file == "cases/" .. id .. ".lua", "Unexpected ABI declaration for " .. id)
        declared[id] = row.file
    end
    for i, row in ipairs(ctx.cases) do
        assert(declared[row.id] and declared[row.id] == row.file and (ctx.scope == "case" or ids[i] == row.id),
               "Invalid native-abi case or path")
    end
end

local function compare_workers(ctx, tools, blocks, matrix, full)
    local expected = behavior(ctx.root, "worker-unit-tests").names()
    local reference = tools.read_json(path.join(ctx.root, "tools/tests/expected.json"))
    assert(#reference.IgnoredTests == 0, "ABI has no ignored worker tests")
    if full then matrix.binaries = {} end
    for key, list in pairs(expected) do
        local block = blocks[key]
        local names = reference.UnitTests[key]
        assert(#list == #names, "ABI inventory count differs for " .. key)
        for i, name in ipairs(list) do assert(names[i] == name, "ABI selector changed: " .. name) end
        if full then
            matrix.binaries[key] = block
        else
            local saved = matrix.binaries[key]
            if key == "cli" then
                assert(saved.worker.path == block.worker.path and saved.worker.sha256 == block.worker.sha256,
                       "ABI CLI worker changed since the original run")
            end
            assert(saved.binary == key and saved.executable == block.executable and saved.sha256 == block.sha256 and
                   #saved.names == #block.names, "ABI harness changed for " .. key)
            for i, name in ipairs(block.names) do
                assert(name == saved.names[i], "ABI worker row changed: " .. name)
            end
        end
    end
    return expected
end

local function guest_rows(ctx, tools, evidence, matrix, check, inventory)
    local seen = {}
    assert(type(matrix.guests) == "table" and #matrix.guests == 9 and evidence.digest(matrix.worker_sha256),
           "ABI guest evidence is incomplete")
    for index, guest in ipairs(matrix.guests) do
        assert(not ctx.cancelled(), "Cancelled before ABI child " .. guest.addon)
        assert(not seen[guest.addon], "Repeated ABI guest " .. guest.addon)
        seen[guest.addon] = true
        local lines = evidence.guest(tools, matrix, guest, index)
        if not inventory then
            try {
                function() assert(check(lines) == true, "Guest verdict missing") end,
                catch {function(err) raise("%s: %s", guest.addon, tostring(err)) end}
            }
        end
    end
    if inventory then assert(check(matrix) == true, "ABI guest inventory did not pass") end
end

function run(ctx)
    local domain = path.join(ctx.root, "tools/pipeline/domains/backlog")
    local core = path.join(ctx.root, "tools/pipeline/core")
    local function load(name) return import(name, {rootdir = domain, anonymous = true}) end
    local tools, evidence, cargo = load("common"), load("abi_evidence"), load("abi_cargo")
    local producer = load("guests")
    local runner = import("runner", {rootdir = core, anonymous = true})
    tools.host(ctx)
    selection(ctx, tools)
    evidence.options(ctx, tools)
    declarations(ctx, tools)
    assert(not ctx.cancelled(), "ABI cancelled before acquisition")
    local full = ctx.scope == "suite"
    local matrix, receipt, log
    if full then matrix, receipt, log = evidence.start(ctx, tools)
    else matrix, receipt, log = evidence.replay(ctx, tools, ids) end
    local blocks, expected, outcome, failure
    try {
        function()
            if full then matrix.revision, matrix.inputs_sha256 = evidence.source(ctx, tools) end
            local env = cargo.platform(ctx, tools)
            if full then
                matrix.platform = env
                matrix.compiler_version = tools.checked(ctx, env.compiler, {"--version"}, "abi-compiler")
                local flags = env.linker == env.lld and {"-flavor", "gnu", "--version"} or {"--version"}
                matrix.linker_version = tools.checked(ctx, env.linker, flags, "abi-linker")
            else
                for key, value in pairs(env) do
                    assert(matrix.platform[key] == value, "ABI platform changed: " .. key)
                end
                assert(tools.sha256(env.worker) == matrix.worker_sha256, "ABI worker artifact changed")
                evidence.verify_guests(ctx, tools, producer, matrix)
            end
            assert(matrix.compiler_version:match("^rustc ") and matrix.linker_version:find("%S"),
                   "Missing ABI compiler or linker version")
            outcome = runner.run_cases(ctx, function(row, file, dir)
                local check = behavior(ctx.root, row.id).check
                if row.id:match("^guest%-") then
                    if full and not matrix.guests then
                        producer.collect(ctx, nil, matrix)
                        evidence.verify_guests(ctx, tools, producer, matrix)
                    end
                    guest_rows(ctx, tools, evidence, matrix, check, row.id == "guest-inventory")
                else
                    if not blocks then
                        if full then matrix.worker_log_sha256 = cargo.collect(ctx, tools, log, env, matrix) end
                        blocks = cargo.read(ctx, tools, log, matrix, env)
                        expected = compare_workers(ctx, tools, blocks, matrix, full)
                    end
                    assert(check(blocks, expected) == true, "ABI worker verdict missing")
                end
                assert(not ctx.cancelled(), "Cancelled while checking " .. row.id)
                tools.write_json(path.join(dir, "abi.json"), {run = matrix.run, id = row.id, source = row.file,
                    source_sha256 = tools.sha256(file), receipt = receipt, receipt_sha256 = ctx.inputs.ReceiptSha256,
                    worker_sha256 = matrix.worker_sha256, worker_log_sha256 = matrix.worker_log_sha256})
                return true
            end)
            assert(not ctx.cancelled(), "ABI cancelled before completion")
            evidence.unchanged(ctx, tools, matrix)
            assert(tools.sha256(env.compiler) == env.compiler_sha256 and tools.sha256(env.linker) == env.linker_sha256 and
                   tools.sha256(env.worker) == matrix.worker_sha256, "ABI tool or worker changed")
            if blocks then
                assert(tools.sha256(log) == matrix.worker_log_sha256, "Original ABI Cargo log changed")
                local worker = blocks.cli.worker
                assert(tools.sha256(worker.path) == worker.sha256, "Changed ABI CLI worker binary")
                for _, block in pairs(blocks) do
                    assert(tools.sha256(block.executable) == block.sha256, "Changed ABI harness " .. block.binary)
                end
            end
            if full then
                assert(#outcome.cases == #ids and #blocks.wreckshop_worker.names == 85 and #blocks.cli.names == 3,
                       "Incomplete native ABI matrix")
                matrix.cases = outcome.cases
                local n = #matrix.guests
                local total = n * 51 + 35
                matrix.counts = {expected_guests = 9, guests = n, passed_guests = n, expected = 494,
                                 executed = total, passed = total, unit_tests = #blocks.wreckshop_worker.names + #blocks.cli.names}
                assert(n == 9 and total == 494, "Incomplete ABI coverage")
            end
            evidence.verify_guests(ctx, tools, producer, matrix)
            if not full then
                assert(tools.sha256(receipt) == ctx.inputs.ReceiptSha256, "ABI receipt changed during replay")
            end
            assert(not ctx.cancelled(), "ABI cancelled during final evidence checks")
        end,
        catch {function(err) failure = tostring(err) end}
    }
    if full then
        if failure then
            try {
                function()
                    matrix.counts = evidence.interrupted(ctx, tools, matrix)
                    local pending = matrix.counts.unstarted
                    if #pending > 0 then failure = failure .. "\nABI guests not started: " .. table.concat(pending, ", ") end
                    local unknown = matrix.counts.unknown
                    if #unknown > 0 then failure = failure .. "\nABI starts unconfirmed: " .. table.concat(unknown, ", ") end
                end,
                catch {function(err) matrix.counts_error = tostring(err) end}
            }
        end
        matrix.finished = os.time()
        matrix.exit_code = failure and 1 or 0
        matrix.result = failure and "fail" or (matrix.diagnostic and "diagnostic" or "pass")
        matrix.error = failure
        tools.write_json(receipt, matrix)
        if matrix.result == "pass" then
            tools.write_json(path.join(ctx.work_dir, "abi-replay.json"),
                {RunId = matrix.run, ReceiptSha256 = tools.sha256(receipt), WorkerLogSha256 = matrix.worker_log_sha256})
        end
    end
    if failure then raise("%s", failure) end
    return outcome
end
