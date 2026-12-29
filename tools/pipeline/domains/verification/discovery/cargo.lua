-- Parse real libtest output. Cargo writes binary announcements on a separate stream.
local f = import("fixture", {rootdir = os.scriptdir(), anonymous = true})

function names(inventory, host, worker_only)
    local selected = {}
    for binary, rows in pairs(inventory.UnitTests) do
        if not worker_only or binary == "wreckshop_worker" or binary == "cli" then
            selected[binary] = f.append({}, rows)
        end
    end
    if not worker_only then
        local extra = assert(inventory.HostUnitGroups[host], "missing host unit groups for " .. host)
        local seen = {}
        for _, field in ipairs(extra) do
            assert(not seen[field] and type(inventory[field]) == "table" and #inventory[field] > 0,
                   "duplicate or missing unit group " .. field)
            seen[field] = true
            f.append(selected.wreckshop, inventory[field])
        end
        assert(seen.SharedPeerWireUnitTests, "missing shared peer wire tests")
    end
    return selected
end

local function summary(line)
    local verdict, pass, fail, ignored, rest = line:match("^test result: (%a+)%. (%d+) passed; (%d+) failed; (%d+) ignored; (.*)$")
    if not verdict then return end
    local measured = rest:match("^(%d+) measured; ") or "0"
    rest = rest:gsub("^%d+ measured; ", ""):gsub("; finished in %d+%.?%d*s$", "")
    local filtered = rest:match("^(%d+) filtered out$")
    if not filtered then return end
    return {verdict = verdict, passed = tonumber(pass), failed = tonumber(fail), ignored = tonumber(ignored),
            filtered = tonumber(filtered), measured = tonumber(measured)}
end

local function parse(text, problems)
    local binaries, blocks, block, summaries = {}, {}, nil, 0
    local function malformed() table.insert(problems, "results: unrecognized or misplaced Cargo test row") end
    for line in text:gmatch("[^\r\n]+") do
        local binary = line:match("^%s*Running .-%((.-)%)%s*$")
        local doc = line:match("^%s*Doc%-tests (%S+)%s*$")
        local count = line:match("^running (%d+) tests?$")
        if binary then
            local name, suffix = binary:gsub("%.exe$", ""):match("([^/\\]+)%-([a-f0-9]+)$")
            if not name or #suffix ~= 16 then table.insert(problems, "results: malformed Cargo binary header")
            else table.insert(binaries, name) end
        elseif doc then table.insert(binaries, "doc:" .. doc)
        elseif count then
            block = {count = tonumber(count), rows = {}, passed = 0, failed = 0, ignored = 0}
            table.insert(blocks, block)
        elseif line:match("^test result:") then
            summaries = summaries + 1
            if block then block.summary = summary(line); block = nil end
        elseif line:match("^test ") then
            local name, status = line:match("^test (.-) %.%.%. (.+)$")
            local reason = status and status:match("^ignored, (.+)$")
            if reason then status = "ignored" end
            local key = ({ok="passed", FAILED="failed", ignored="ignored"})[status]
            if not block or not key or name == "" then malformed()
            else
                block[key] = block[key] + 1
                table.insert(block.rows, {name = name:gsub(" %- should panic$", ""), status = key, reason = reason})
            end
        end
    end
    if summaries ~= #blocks then table.insert(problems, "results: expected one Cargo summary per test block") end
    if #binaries ~= #blocks then
        table.insert(problems, "results: " .. #binaries .. " test binaries but " .. #blocks .. " result blocks")
    end
    return binaries, blocks
end

function verdict(text, expected, allowed, exit)
    local problems, executed, wanted, skipped, covered = {}, {}, {}, {}, {}
    local binaries, blocks = parse(text, problems)
    local ignored = {}
    for _, id in ipairs(allowed or {}) do ignored[id] = true end
    for binary, rows in pairs(expected) do
        for _, name in ipairs(rows) do table.insert(wanted, binary .. ": " .. name) end
    end
    local passed, filtered = 0, 0
    for i, block in ipairs(blocks) do
        local binary, stats = binaries[i] or "unknown", block.summary
        local total = stats and stats.passed + stats.failed + stats.ignored
        if #block.rows ~= total or block.count ~= total then
            table.insert(problems, "results: " .. binary .. " lists " .. #block.rows .. " tests, Cargo announced " ..
                         block.count .. " and totalled " .. tostring(total))
        elseif stats.verdict ~= "ok" or stats.measured ~= 0 or stats.passed ~= block.passed or
               stats.failed ~= block.failed or stats.ignored ~= block.ignored then
            table.insert(problems, "results: " .. binary .. " Cargo verdict or status counts disagree with the test rows")
        end
        if stats then filtered = filtered + stats.filtered end
        for _, test in ipairs(block.rows) do
            local key = binary .. ": " .. test.name
            table.insert(executed, key)
            if test.status == "ignored" then
                table.insert(skipped, {what=key, reason=test.reason or "missing: Cargo printed no reason"})
                if not ignored[key] then table.insert(problems, "results: ignored case " .. key) end
            elseif test.status == "failed" then table.insert(problems, "results: failed case " .. key)
            else
                passed = passed + 1
                local code, rest = test.name:match("([^:]+)$"):match("^([a-z]%d+)_(.*)$")
                if code and not rest:match("^control_") and (binary == "wreckshop_worker" or binary == "cli") then
                    covered[code:upper()] = true
                end
            end
        end
    end
    if filtered > 0 then table.insert(problems, "results: " .. filtered .. " cases filtered out") end
    f.append(problems, f.compare(wanted, executed))
    if exit ~= 0 then table.insert(problems, "results: cargo test exited with code " .. tostring(exit)) end
    return {problems = problems, skipped = skipped, covered = covered,
            counts = {expected = #wanted, executed = #executed, passed = passed}}
end

-- The command is passed to a backend. The backend returns captured text and the actual exit status.
function workspace(inventory, host, execute)
    local text, status = execute({"test", "--workspace", "--locked", "--offline"})
    local result = verdict(text, names(inventory, host, false), inventory.IgnoredTests, status)
    if #result.problems == 0 then
        local output, code = execute({"run", "--locked", "--offline", "-p", "wreckshop", "--", "--catalog"})
        if code ~= 0 then table.insert(result.problems, "results: --catalog exited with code " .. tostring(code))
        else
            local items = {}
            for line in output:gmatch("[^\r\n]+") do table.insert(items, line) end
            f.append(result.problems, f.compare(inventory.Catalog, items))
        end
    end
    return result
end

function worker(inventory, execute)
    local text, status = execute({"test", "-p", "wreckshop-worker", "--locked", "--offline"})
    return verdict(text, names(inventory, nil, true), inventory.IgnoredTests, status)
end
