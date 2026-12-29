local root = path.join(os.scriptdir(), "../../..")
local files = import("domains.build.files", {rootdir = root, anonymous = true})
local data = import("core.data", {rootdir = root, anonymous = true})
local f = import("fixture", {rootdir = os.scriptdir(), anonymous = true})

local function git(folder, args, settings)
    return (os.iorunv("git", table.join({"--no-optional-locks", "-C", folder}, args),
                       {addenvs = {GIT_CONFIG_NOSYSTEM = "1", GIT_CONFIG_GLOBAL = settings}}))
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

function diff(folder, settings)
    local text = git(folder, {"diff", "HEAD", "--binary", "--no-ext-diff"}, settings)
    local index = git(folder, {"diff", "--cached", "--raw", "--no-abbrev", "--no-renames", "--no-ext-diff", "HEAD", "--"}, settings)
    local names = git(folder, {"ls-files", "-z", "--others", "--exclude-standard"}, settings)
    local parts = {text, index}
    for name in names:gmatch("[^%z]+") do
        table.insert(parts, name .. "\0" .. files.file_hash(path.join(folder, name)))
    end
    return files.digest(table.concat(parts, "\0"))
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
    local dir = f.checkout(ctx, work, {"addons/rust/movement", "addons/c/movement", "experiences", "sdk/abi",
        "sdk/languages/csharp/README.md", "README.md", "game/runtime/bindings", "game/runtime/addon-worker",
        "tools/pipeline/domains/build", "tools/pipeline/domains/backlog", "tools/pipeline/core", "tools/tests/suites/native-abi"})
    local rows = {}
    for _, name in ipairs({"experiences", "addons/rust/movement", "addons/c/movement"}) do
        local inputs = {name}
        if name ~= "experiences" then
            f.append(inputs, {"sdk/abi", "game/runtime/bindings", "game/runtime/addon-worker", "tools/pipeline/domains/build",
                "tools/pipeline/domains/backlog", "tools/pipeline/core", "tools/tests/suites/native-abi"})
        end
        rows[name] = {paths = inputs, before = snapshot(dir, inputs)}
    end
    return dir, rows
end

function states(dir, rows)
    local result = {}
    for name, row in pairs(rows) do table.insert(result, name .. ": " .. changed(dir, row.before, row.paths)) end
    return result
end

function runtime(dir, profile)
    local inputs = {"sdk/runtimes/" .. profile, "tools/pipeline/domains/build", "tools/pipeline/core"}
    if profile == "dotnet" then f.append(inputs, {"Cargo.toml", "Cargo.lock", ".cargo", "tools/addons/dotnet"})
    else table.insert(inputs, "sdk/abi/abi.h") end
    return files.fingerprint(snapshot(dir, inputs))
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
