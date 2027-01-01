local root = path.join(os.scriptdir(), "../../..")
local files = import("domains.build.files", {rootdir = root, anonymous = true})
local data = import("core.data", {rootdir = root, anonymous = true})
local f = import("fixture", {rootdir = os.scriptdir(), anonymous = true})
local build = import("domains.build.process", {rootdir = root, anonymous = true})

local function freshness()
    return import("domains.build.freshness", {rootdir=root, anonymous=true})
end

-- Git output is bytes. os.iorunv guesses an encoding from the first kilobyte, so
-- a listing that holds two NUL bytes there comes back decoded as UTF-16.
local function run(args, settings)
    local capture = os.tmpfile()
    local out, err = capture .. ".out", capture .. ".err"
    local code, problem = build.guarded(os.host(), function()
        local status, errors = os.execv("git", args, {try = true, stdout = out, stderr = err,
            setenvs = {GIT_CONFIG_NOSYSTEM = "1", GIT_CONFIG_GLOBAL = settings}})
        return status, errors
    end)
    local bytes = code == 0 and io.readfile(out, {encoding = "binary"})
    local reason = os.isfile(err) and io.readfile(err, {encoding = "binary"}) or ""
    os.tryrm(out)
    os.tryrm(err)
    if not bytes then
        if reason:trim() == "" then reason = tostring(problem or "no reason given") end
        raise("git failed with status %s: %s", tostring(code), reason)
    end
    return bytes
end

local function git(folder, args, settings)
    return run(table.join({"--no-optional-locks", "-C", folder}, args), settings)
end

function init(work)
    local folder, settings = path.join(work, "repository"), path.join(work, "gitconfig")
    f.write(settings, "[core]\n\tautocrlf = false\n[user]\n\tname = control\n\temail = control@example.invalid\n")
    os.mkdir(folder)
    git(folder, {"init", "-q"}, settings)
    f.write(path.join(folder, "control.txt"), "baseline\n")
    git(folder, {"add", "control.txt"}, settings)
    git(folder, {"commit", "-q", "-m", "control"}, settings)
    return folder, settings
end

-- The digest that builds record, taken with this fixture's Git settings.
function diff(folder, settings)
    local e = {git = "git", files = files, invoke = function(_, _, args) return run(args, settings) end}
    return freshness().diff(e, folder)
end

function snapshot(dir, paths)
    return files.snapshot(dir, paths)
end

function changed(dir, before, paths)
    local after = snapshot(dir, paths)
    local names = {}
    for name in pairs(before) do table.insert(names, name) end
    for name in pairs(after) do if not before[name] then table.insert(names, name) end end
    if #names == 0 then return "stale: the receipt lists no inputs" end
    table.sort(names)
    for _, name in ipairs(names) do
        if before[name] ~= after[name] then return "stale: " .. (name:match("^engine/") and "engine" or name) end
    end
    return "current"
end

function record(inventory, id)
    local item = f.find(inventory.Packages, id)
    local suite = f.find(inventory.Suites, item.Suite)
    local parts = {}
    for _, entry in ipairs({item, suite}) do
        for key, value in pairs(entry) do
            local encoded = type(value) == "table" and table.concat(value, "\0") or tostring(value)
            table.insert(parts, key .. "=" .. encoded)
        end
    end
    for _, key in ipairs(f.find(inventory.Suites, "worker-abi").Cases) do
        if key:match("^[VR]%d+$") then table.insert(parts, "wire" .. #parts .. "=" .. key) end
    end
    table.sort(parts)
    return files.digest(table.concat(parts, "\n"))
end

function guests(ctx, work)
    local inventory = f.load(ctx)
    local provider = freshness()
    local inputs = {"experiences", "sdk/languages/csharp/Tick.cs", "README.md"}
    local rows, seen = {}, {}
    for _, name in ipairs(inputs) do seen[name] = true end
    for _, id in ipairs({"movement-rust", "movement-c"}) do
        local item = f.find(inventory.Packages, id)
        local paths = provider.guest_inputs(ctx, item)
        rows[item.Path] = {addon=id, inputPaths=paths, inputRecordSha256=record(inventory,id)}
        for _, name in ipairs(paths) do
            if not seen[name] then table.insert(inputs, name); seen[name] = true end
        end
    end
    local dir = f.checkout(ctx, work, inputs)
    for _, row in pairs(rows) do row.inputs = snapshot(dir, row.inputPaths) end
    rows.experiences = {before=snapshot(dir, {"experiences"})}
    return dir, rows, inventory
end

function states(ctx, dir, rows, inventory)
    local provider = freshness()
    local result = {}
    for name, row in pairs(rows) do
        local verdict = row.addon and provider.state(ctx, dir, row, inventory) or changed(dir, row.before, {"experiences"})
        table.insert(result, name .. ": " .. verdict)
    end
    return result
end

function publish(dir, receipt)
    if receipt.result == "pass" then
        if receipt.exitCode ~= 0 then receipt.result, receipt.error = "fail", "nonzero or missing exit code" end
        for _, field in ipairs(receipt.required or {}) do
            local value = receipt.build[field]
            if type(value) ~= "string" or value == "" or value:match("^missing:") then
                receipt.result, receipt.error = "fail", "Receipt lacks a required field: build." .. field
                break
            end
        end
    end
    if receipt.result ~= "pass" and receipt.exitCode == 0 then receipt.exitCode = 1 end
    local file = path.join(dir, "result.json")
    files.write_record(file, receipt)
    local actual = data.read(file)
    assert(actual.subject == receipt.subject and actual.run == receipt.run, "published receipt identity differs")
    return actual
end

function stale(root_dir)
    local result = {}
    for _, dir in ipairs(os.dirs(path.join(root_dir, "runs", "*"))) do
        local id = path.filename(dir)
        local status
        try {
            function()
                local receipt = data.read(path.join(dir, "result.json"))
                assert(receipt.run == id and receipt.subject == "workspace/test", "receipt identity differs")
                status = changed(root_dir, receipt.inputs, receipt.paths)
                if receipt.result ~= "pass" then status = status .. ", receipt result " .. receipt.result end
            end,
            catch {function() status = "invalid: the receipt cannot be read" end}
        }
        table.insert(result, "workspace/test/" .. id .. " " .. status)
    end
    return result
end
