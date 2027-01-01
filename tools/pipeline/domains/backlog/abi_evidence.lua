-- A focused check opens one closed native receipt and never starts the matrix.
local subject = "game/runtime/addon-worker/abi"
local languages = {"rust", "c", "cpp", "zig", "odin", "c3", "assemblyscript", "csharp", "luau"}

function digest(value)
    return type(value) == "string" and #value == 64 and value:match("^[0-9A-F]+$") ~= nil
end

local function label(text)
    return type(text) == "string" and #text > 0 and #text <= 40 and text:match("^[a-z0-9][a-z0-9%-]*$")
           and not text:find("--", 1, true) and text:sub(-1) ~= "-"
end

local function valid_run(id)
    if type(id) ~= "string" then return false end
    local compact = id:gsub("%-", "")
    return #compact == 32 and compact:match("^%x+$") and
           (id == compact or id == table.concat({compact:sub(1,8), compact:sub(9,12), compact:sub(13,16),
                                                  compact:sub(17,20), compact:sub(21)}, "-"))
end

function options(ctx, common)
    local full = ctx.scope == "suite"
    local worker = ctx.cases[1].id:match("^worker%-")
    local allowed = full and {KeepRuns = true, RunLabel = true} or
                    {RunId = true, ReceiptSha256 = true, WorkerLogSha256 = worker}
    for key, value in pairs(ctx.inputs) do
        if key == "GuestToolRecords" then
            common.guest_records(ctx,value)
        else
            assert(allowed[key] or common.option(key,value,ctx), "Invalid native-abi input " .. tostring(key))
        end
    end
    local opt = ctx.inputs
    if full then
        assert(opt.RunLabel == nil or label(opt.RunLabel), "Bad native-abi RunLabel")
        assert(opt.KeepRuns == nil or (type(opt.KeepRuns) == "number" and opt.KeepRuns % 1 == 0 and
               opt.KeepRuns >= 1 and opt.KeepRuns <= 2147483647), "Bad native-abi KeepRuns")
    else
        assert(valid_run(opt.RunId) and digest(opt.ReceiptSha256) and (not worker or digest(opt.WorkerLogSha256)),
               "Focused ABI checks require RunId, ReceiptSha256 and WorkerLogSha256 for Cargo")
    end
end

-- Pin both the working tree and index. Git's commit alone omits untracked
-- files and staged changes undone only on disk.
function source(ctx, tools)
    local env = tools.build_env(ctx)
    local program = assert(env.git, "Missing ABI backend Git")
    local function git(args)
        assert(not ctx.cancelled(), "ABI source snapshot cancelled")
        return env.invoke(env, program, table.join({"--no-optional-locks", "-C", ctx.root}, args))
    end
    local revision = git({"rev-parse", "HEAD"}):gsub("%s+$", "")
    assert(#revision == 40 and revision:match("^%x+$"), "Missing ABI source revision")
    local files = git({"ls-files", "-z", "--others", "--exclude-standard"})
    local parts = {revision, program, tools.sha256(program),
        tools.digest(git({"diff", "HEAD", "--binary", "--no-ext-diff", "--no-textconv"})),
        tools.digest(git({"diff", "--cached", "--raw", "--no-abbrev", "--no-renames", "--no-ext-diff", "HEAD", "--"}))}
    local records = {}
    for name, pin in pairs(ctx.inputs.GuestToolRecords or {}) do
        local record = path.join(tools.tool(ctx, name), ".record")
        assert(tools.sha256(record) == pin:upper(), "Changed ABI guest SDK " .. name)
        table.insert(records, name .. "=" .. pin:upper())
    end
    table.sort(records)
    table.insert(parts, table.concat(records, "\n"))
    for file in files:gmatch("[^%z]+") do
        table.insert(parts, file .. "\0" .. tools.sha256(path.join(ctx.root, file)))
    end
    local inputs = {"Cargo.toml", "Cargo.lock", ".cargo", "xmake.lua", "game/Cargo.toml",
        "game/runtime/addon-worker", "game/runtime/bindings", "addons", "sdk",
        "tools/addons/dotnet/bindings.proj", "tools/addons/dotnet/pack/Cargo.toml", "tools/addons/dotnet/pack/src",
        "tools/pipeline/core", "tools/pipeline/backends/" .. ctx.host,
        "tools/pipeline/domains/build", "tools/pipeline/domains/backlog",
        "tools/tests/expected.json", "tools/tests/register.json"}
    for _, suite in ipairs({"native-abi", "native-guests"}) do
        local prefix = "tools/tests/suites/" .. suite .. "/"
        table.insert(inputs, prefix .. "suite.json")
        table.insert(inputs, prefix .. "run.lua")
        for _, row in ipairs(tools.read_json(path.join(ctx.root, prefix, "suite.json")).cases) do
            assert(row.file == "cases/" .. row.id .. (suite == "native-abi" and ".lua" or ".json") and
                   row.id:match("^[a-z0-9%-]+$"), "Unexpected ABI case source")
            table.insert(inputs, prefix .. row.file)
        end
    end
    table.insert(parts, tools.snapshot(ctx, inputs))
    return revision, tools.digest(table.concat(parts, "\0"))
end

local function workspace(ctx, run)
    assert(valid_run(run), "Expected the original verification RunId")
    local dir = path.join(ctx.root, ".data/validation/verification", run)
    assert(os.isdir(dir) and not os.islink(dir), "Missing verification workspace " .. run)
    return dir
end

function start(ctx, tools)
    local run = path.filename(path.directory(ctx.work_dir))
    assert(path.directory(ctx.work_dir) == workspace(ctx, run), "ABI requires the master verification workspace")
    local matrix = {schema = 1, subject = subject, run = run, suite = ctx.name, scope = "suite",
        host = ctx.host, target = ctx.target, arch = ctx.target_arch, offline = ctx.offline,
        started = os.time(), work_dir = ctx.work_dir, keep_runs = ctx.inputs.KeepRuns or 5,
        label = ctx.inputs.RunLabel, diagnostic = ctx.diagnostic == true}
    local start_record = path.join(ctx.work_dir, "abi-started.json")
    tools.write_json(start_record, matrix)
    matrix.start_sha256 = tools.sha256(start_record)
    return matrix, path.join(ctx.work_dir, "abi-result.json"), path.join(ctx.work_dir, "abi-cargo.json")
end

local function original(ctx, tools, ids)
    local run = ctx.inputs.RunId
    local root = workspace(ctx, run)
    local batch = tools.read_json(path.join(root, "result.json"))
    assert(batch.schema == 1 and batch.run == run and batch.result == "pass" and batch.diagnostic == false and
           batch.host == ctx.host and batch.target == ctx.target and batch.offline == ctx.offline and
           batch.host_arch == ctx.host_arch and batch.target_arch == ctx.target_arch,
           "Require the original completed verification batch on the original target")
    local work, selection
    for i, row in ipairs(batch.selections) do
        if row.suite == ctx.name then
            assert(not work and row.scope == "suite" and row.result == "pass" and
                   row.work == i .. "-" .. ctx.name, "Expected exactly one full ABI selection")
            for _, list in ipairs({"requested", "observed", "completed"}) do
                assert(#row[list] == #ids, "Incomplete ABI selection")
                for j, id in ipairs(ids) do assert(row[list][j] == id, "ABI selection differs for " .. id) end
            end
            work = path.join(root, row.work)
            selection = row
        end
    end
    assert(work and os.isdir(work) and not os.islink(work), "Missing original ABI selection")
    assert(batch.startedUtc <= selection.startedUtc and selection.startedUtc <= selection.finishedUtc and
           selection.finishedUtc <= batch.finishedUtc, "Invalid ABI selection interval")
    return work, selection
end

function unchanged(ctx, tools, matrix)
    local start_record = path.join(matrix.work_dir, "abi-started.json")
    assert(tools.sha256(start_record) == matrix.start_sha256, "Changed ABI start record")
    local saved = tools.read_json(start_record)
    for _, key in ipairs({"schema", "subject", "run", "suite", "scope", "host", "target", "arch", "offline",
                          "started", "work_dir", "keep_runs", "label", "diagnostic"}) do
        assert(saved[key] == matrix[key], "ABI start differs for " .. key)
    end
    local revision, fingerprint = source(ctx, tools)
    assert(revision == matrix.revision and fingerprint == matrix.inputs_sha256, "ABI revision or inputs changed")
end

-- Replay verifies against the original suite work area. Never redirect
-- writes by changing the current runner's context or selected case.
function verify_guests(ctx, tools, producer, matrix)
    assert(not ctx.cancelled() and type(matrix.guests) == "table" and #matrix.guests == #languages and
           matrix.run == path.filename(path.directory(matrix.work_dir)) and digest(matrix.worker_sha256),
           "Incomplete or displaced ABI guest matrix")
    local original = {}
    for key, value in pairs(ctx) do original[key] = value end
    original.work_dir, original.scope = matrix.work_dir, matrix.scope
    producer.verify(original, matrix)
    local previous = matrix.started
    local exits = {}
    for i, row in ipairs(matrix.guests) do
        local lang = languages[i]
        local exit = path.join(matrix.work_dir, "native-logs", "worker-" .. lang, "exit.json")
        assert(row.language == lang and row.run == matrix.run and row.suite == matrix.suite and
               row.worker_sha256 == matrix.worker_sha256 and row.started >= previous and
               row.finished >= row.started and row.finished <= (matrix.finished or os.time()),
               "Wrong ABI guest identity or time for " .. lang)
        previous = row.finished
        -- Bind each original process record, including times, to the matrix.
        exits[i] = tools.sha256(exit)
        if matrix.guest_exit_sha256 then
            assert(exits[i] == matrix.guest_exit_sha256[i], "Changed ABI worker exit for " .. lang)
        end
    end
    if ctx.scope == "suite" and not matrix.guest_exit_sha256 then matrix.guest_exit_sha256 = exits end
    assert(#matrix.guest_exit_sha256 == #languages, "Missing original ABI worker exits")
end

-- The producer checks the child, actual payload, module, exit and retained paths.
-- Each case still consumes the bytes that match that child's recorded log.
function guest(tools, matrix, row, index)
    local lang = assert(languages[index], "Unexpected ABI guest number")
    local log = path.join(matrix.work_dir, "native-logs", "worker-" .. lang, "stdout.log")
    assert(row.log == log and row.language == lang and not os.islink(log), "Displaced ABI guest log for " .. lang)
    local bytes = io.readfile(log, {encoding = "binary"})
    assert(tools.digest(bytes) == row.log_sha256, "Changed ABI guest log for " .. lang)
    return tools.lines(bytes)
end

-- Collection can fail before it returns. Keep observed starts, including
-- failed workers, separate from fixtures that were merely scheduled.
function interrupted(ctx, tools, matrix)
    local data = import("data", {rootdir=path.join(ctx.root, "tools/pipeline/core"), anonymous=true})
    local counts = {expected = 494, expected_guests = 9, guests = 0, passed_guests = 0,
                    unstarted = data.array(), incomplete = data.array(), unknown = data.array()}
    for i, lang in ipairs(languages) do
        local id = "movement-" .. lang
        local logs = path.join(ctx.work_dir, "native-logs", "worker-" .. lang)
        local file = path.join(logs, "started.json")
        local child = matrix.guests and matrix.guests[i]
        local state = "unstarted"
        try {
            function()
                local exit = path.join(logs, "exit.json")
                assert(not os.islink(path.directory(logs)) and not os.islink(logs) and not os.islink(file),
                       "Linked ABI start")
                if not os.exists(file) then
                    assert(not child and not os.islink(exit), "Unconfirmed ABI start")
                    if os.exists(exit) then
                        local observed = tools.read_json(exit)
                        assert(data.is_object(observed) and observed.started == false, "Unconfirmed ABI start")
                    else
                        local command = path.join(logs, "command.json")
                        assert(not os.exists(command) and not os.islink(command), "Unconfirmed ABI start")
                    end
                    return
                end
                local start = tools.read_json(file)
                assert(data.is_object(start) and start.started == true and type(start.start_time) == "number" and
                       start.start_time >= matrix.started and start.start_time <= os.time(), "Invalid ABI start")
                state = "incomplete"
                if not child then return end
                assert(not os.islink(exit), "Linked ABI exit")
                local observed = tools.read_json(exit)
                if child.addon == id and child.run == matrix.run and child.entered == true and
                   child.result == "pass" and child.exit_code == 0 and child.passed == 51 and
                   observed.started == true and observed.start_time == start.start_time and
                   observed.exit_code == 0 and observed.status == 0 and observed.timed_out == false and
                   not observed.interrupted and observed.finished >= start.start_time and
                   observed.finished <= child.finished and child.process_sha256 == tools.process_proof(logs) and
                   child.receipt_sha256 == tools.sha256(child.receipt) then
                    state = "passed"
                end
            end,
            catch {function()
                if state == "unstarted" then state = "unknown" end
            end}
        }
        if state == "passed" or state == "incomplete" then counts.guests = counts.guests + 1 end
        if state == "passed" then
            counts.passed_guests = counts.passed_guests + 1
        else
            table.insert(counts[state], id)
        end
    end
    return counts
end

function replay(ctx, tools, ids)
    local opt = ctx.inputs
    local work, selection = original(ctx, tools, ids)
    local result, log = path.join(work, "abi-result.json"), path.join(work, "abi-cargo.json")
    assert(tools.sha256(result) == opt.ReceiptSha256, "ABI receipt digest differs")
    local matrix = tools.read_json(result)
    assert(tools.sha256(result) == opt.ReceiptSha256 and matrix.schema == 1 and matrix.subject == subject and
           matrix.suite == ctx.name and matrix.scope == "suite" and matrix.run == opt.RunId and
           matrix.work_dir == work and matrix.diagnostic == false and matrix.host == ctx.host and matrix.target == ctx.target and matrix.arch == ctx.target_arch and
           matrix.offline == ctx.offline and matrix.result == "pass" and matrix.exit_code == 0 and
           type(matrix.started) == "number" and type(matrix.finished) == "number" and
           matrix.started <= matrix.finished and matrix.finished <= os.time() and
           selection.startedUtc <= os.date("!%Y-%m-%dT%H:%M:%SZ", matrix.started) and
           os.date("!%Y-%m-%dT%H:%M:%SZ", matrix.finished) <= selection.finishedUtc and
           digest(matrix.worker_sha256) and digest(matrix.worker_log_sha256), "Incomplete native ABI receipt")
    local counts = matrix.counts
    assert(counts.expected == 494 and counts.executed == 494 and counts.passed == 494 and
           counts.expected_guests == 9 and counts.guests == 9 and counts.passed_guests == 9 and
           counts.unit_tests == 88 and #matrix.cases == #ids, "Incomplete ABI run counts")
    for i, id in ipairs(ids) do
        local row = matrix.cases[i]
        assert(row.id == id and row.file == "cases/" .. id .. ".lua" and row.result == "pass",
               "Incomplete original ABI verdict for " .. id)
    end
    if opt.WorkerLogSha256 then
        assert(opt.WorkerLogSha256 == matrix.worker_log_sha256, "Supplied Cargo digest differs from original")
    end
    unchanged(ctx, tools, matrix)
    return matrix, result, log
end
