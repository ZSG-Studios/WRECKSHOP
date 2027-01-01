-- Importing this module never imports a suite. Read only direct declarations.
local data = import("data", {rootdir = os.scriptdir(), anonymous = true})
local json = import("core.base.json", {anonymous = true})

function copy(value)
    if type(value) ~= "table" or value == json.purenull then return value end
    local clone = json.is_marked_as_array(value) and data.array() or {}
    for key, item in pairs(value) do clone[key] = copy(item) end
    return clone
end

function slug(value)
    return type(value) == "string" and value:match("^[a-z0-9][a-z0-9%-]*$") ~= nil
        and not value:find("--", 1, true) and value:sub(-1) ~= "-"
end

local function directory(dir)
    if not path.is_absolute(dir) or os.islink(dir) or not os.isdir(dir) then
        raise("Expected ordinary absolute suite directory %s", dir)
    end
end

local function checked_file(dir, file, label, index)
    if type(file) ~= "string" or file:find("[^a-zA-Z0-9%._/%-]") or file:find("//", 1, true)
       or file:sub(1,1) == "/" or file:sub(-1) == "/" or file == "" then
        raise("Invalid relative source for %s", label)
    end
    local current = dir
    for segment in file:gmatch("[^/]+") do
        if segment:sub(1,1) == "." or segment:sub(-1) == "." then
            raise("Invalid source segment for %s [%s]", label, file)
        end
        if not index[current] then
            directory(current)
            local names = {}
            for _, child in ipairs(os.filedirs(path.join(current, "*"))) do names[path.filename(child)] = true end
            index[current] = names
        end
        if not index[current][segment] then raise("Missing or misnamed source for %s [%s]", label, file) end
        current = path.join(current, segment)
        if os.islink(current) then raise("Linked source for %s [%s]", label, file) end
    end
    if not os.isfile(current) or (os.filesize(current) or 0) < 1 then
        raise("Missing or empty source for %s [%s]", label, file)
    end
    return current
end

-- Use the same current-experience check for primary and isolated startup.
function startup(inventory, subject)
    local count = 0
    for _, experience in ipairs(inventory.Experiences) do
        if experience.Id == subject and experience.State == "current" and experience.Suite == "startup" then
            count = count + 1
        end
    end
    assert(subject == "blank" and count == 1, "Expected the registered blank startup experience")
end

function read(suite_dir)
    directory(suite_dir)
    local name = path.filename(suite_dir)
    if not slug(name) then raise("Invalid suite folder %s", suite_dir) end
    local index = {}
    local filename = checked_file(suite_dir, "suite.json", name, index)
    local digest = hash.sha256(filename)
    local manifest = data.read(filename)
    if not data.is_object(manifest) or manifest.schema ~= 1 or manifest.name ~= name
        or manifest.coordinator ~= "run.lua" or not data.is_array(manifest.cases) or #manifest.cases == 0 then
        raise("Invalid suite declaration in %s", filename)
    end
    checked_file(suite_dir, manifest.coordinator, name, index)
    local seen, files = {}, {["run.lua"] = true, ["suite.json"] = true}
    for _, row in ipairs(manifest.cases) do
        if not data.is_object(row) or not slug(row.id) or seen[row.id] then
            raise("Invalid or duplicate case in %s", filename)
        end
        local label = name .. "/" .. row.id
        if type(row.file) ~= "string" or not (row.file:match("%.json$") or row.file:match("%.lua$"))
            or files[row.file:lower()] then raise("Invalid or repeated source for %s", label) end
        checked_file(suite_dir, row.file, label, index)
        seen[row.id], files[row.file:lower()] = true, true
    end
    if hash.sha256(filename) ~= digest then raise("Registration changed while reading %s", name) end
    manifest.manifest_digest = digest
    manifest.suite_dir = suite_dir
    return manifest
end

function discover(root, listing)
    local base = path.join(root, "tools", "tests", "suites")
    directory(base)
    local suites, pending, seen = {}, {}, {}
    local baseline = path.join(root, "tools", "tests", "expected.json")
    local counts, required, names = {}, {}, {}
    if not os.isfile(baseline) and os.isfile(path.join(root, "xmake.lua")) then
        raise("Missing expected.json registration baseline")
    end
    if os.isfile(baseline) then
        local inv = data.read(baseline)
        if not data.is_object(inv.RegisteredCounts) or not data.is_array(inv.RequiredSuites) or #inv.RequiredSuites == 0 then
            raise("Missing registered suite baseline")
        end
        counts, required = inv.RegisteredCounts, inv.RequiredSuites
        for _, name in ipairs(required) do
            if not slug(name) or names[name] or type(counts[name]) ~= "number" or counts[name] < 1 or counts[name] % 1 ~= 0 then
                raise("Invalid or repeated required suite")
            end
            names[name] = true
        end
        for name in pairs(counts) do if not names[name] then raise("Unexpected count for %s", name) end end
    end
    local function register(dir)
        local suite = read(dir)
        if #required > 0 then
            local count = counts[suite.name]
            if not count then raise("Suite %s is absent from expected.json registration baseline", suite.name) end
            if count ~= #suite.cases then
                raise("Expected %d registered cases in %s, found %d", count, suite.name, #suite.cases)
            end
        end
        table.insert(suites, suite)
    end
    local dirs = os.dirs(path.join(base, "*"))
    table.sort(dirs)
    for _, dir in ipairs(dirs) do
        directory(dir)
        local name = path.filename(dir)
        if seen[name] then raise("Duplicate suite %s", name) end
        seen[name] = true
        local source = path.join(dir, "suite.json")
        if os.exists(source) or os.islink(source) then
            if listing then
                try {
                    function() register(dir) end,
                    catch { function(err) table.insert(pending, {name=name, reason="invalid", detail=tostring(err)}) end }
                }
            else
                register(dir)
            end
        elseif os.isfile(path.join(dir, "suite.psd1")) or os.isdir(path.join(dir, "cases")) or
               os.isfile(path.join(dir, "run.lua")) then
            table.insert(pending, {name=name, reason=names[name] and "missing" or "unported"})
        end
    end
    if #required > 0 then
        local registered = {}
        for _, suite in ipairs(suites) do registered[suite.name] = true end
        for _, item in ipairs(pending) do registered[item.name] = true end
        for _, name in ipairs(required) do
            if not registered[name] then table.insert(pending, {name=name, reason="missing"}) end
        end
    end
    return suites, pending
end

function select_cases(suites, selectors)
    if not data.is_array(selectors) or #selectors == 0 then raise("Expected an explicit selection") end
    local by_name, plans, seen = {}, {}, {}
    for _, suite in ipairs(suites) do
        if by_name[suite.name] then raise("Duplicate suite %s", suite.name) end
        by_name[suite.name] = suite
    end
    for _, selector in ipairs(selectors) do
        if type(selector) ~= "string" then raise("Invalid test selector") end
        local name, id = selector:match("^([^/]+)/([^/]+)$")
        if not name then name = selector end
        if not slug(name) or (id and not slug(id)) then raise("Invalid test selector %s", selector) end
        local suite = by_name[name]
        if not suite then raise("Unknown or unported suite %s", name) end
        local cases = {}
        for _, row in ipairs(suite.cases) do
            if not id or id == row.id then
                local identity = name .. "/" .. row.id
                if seen[identity] then raise("Overlapping selection at %s", identity) end
                seen[identity] = true
                table.insert(cases, copy(row))
            end
        end
        if #cases == 0 or (id and #cases ~= 1) then raise("Unknown or ambiguous case %s", selector) end
        table.insert(plans, {name = name, scope = id and "case" or "suite", suite_dir = suite.suite_dir,
                            coordinator = suite.coordinator, cases = cases, selector = selector,
                            manifest_digest = suite.manifest_digest})
    end
    return plans
end

local failures = {"skipped", "ignored", "failed", "diagnostic", "incomplete", "cancelled", "blocked",
                  "unstarted", "failure", "error", "errors"}

local function passing(result, run, progress)
    if not data.is_object(result) or (result.result ~= "pass" and not (progress and result.result == nil)) or
       (result.success ~= nil and result.success ~= true) then return false end
    for _, key in ipairs({"run", "run_id", "runId"}) do
        if result[key] ~= nil and result[key] ~= run then return false end
    end
    for _, key in ipairs(failures) do
        local status = result[key]
        if status ~= nil and status ~= false and status ~= 0 then return false end
    end
    for _, key in ipairs({"exit_code", "exitCode", "exit"}) do
        if result[key] ~= nil and result[key] ~= 0 then return false end
    end
    return true
end

local cardinality = {"passed", "total", "count", "expected", "selected", "executed"}

function matches_case(plan, index, row, run, progress)
    local expected = plan.cases[index]
    if not expected or not passing(row, run, progress) or row.id ~= expected.id or row.file ~= expected.file or
       (row.suite ~= nil and row.suite ~= plan.name) or (row.scope ~= nil and row.scope ~= plan.scope) then
        return false
    end
    if row.counts ~= nil then
        if not data.is_object(row.counts) then return false end
        for _, key in ipairs(failures) do
            if row.counts[key] ~= nil and row.counts[key] ~= 0 then return false end
        end
    end
    for _, key in ipairs(cardinality) do
        if (row[key] ~= nil and row[key] ~= 1) or
           (row.counts and row.counts[key] ~= nil and row.counts[key] ~= 1) then return false end
    end
    return true
end

function validate(plan, result, run)
    if not passing(result, run) or result.suite ~= plan.name or result.scope ~= plan.scope
        or not data.is_array(result.cases) or #result.cases ~= #plan.cases then
        raise("%s requires one passing %s verdict for %d selected cases", plan.name, plan.scope, #plan.cases)
    end
    if result.counts ~= nil then
        if not data.is_object(result.counts) then raise("Invalid counts for %s", plan.name) end
        for _, key in ipairs(failures) do
            if result.counts[key] ~= nil and result.counts[key] ~= 0 then
                raise("Conflicting %s result count for %s", key, plan.name)
            end
        end
    end
    for _, key in ipairs(cardinality) do
        if (result[key] ~= nil and result[key] ~= #plan.cases) or
           (result.counts and result.counts[key] ~= nil and result.counts[key] ~= #plan.cases) then
            raise("Conflicting %s result count for %s", key, plan.name)
        end
    end
    for index, row in ipairs(result.cases) do
        if not matches_case(plan, index, row, run) then
            local id = type(row) == "table" and row.id or "?"
            local file = type(row) == "table" and row.file or "?"
            raise("Unexpected, failed or repeated case %s/%s [%s]", plan.name, tostring(id), tostring(file))
        end
    end
    return true
end
