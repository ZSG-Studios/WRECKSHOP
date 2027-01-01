-- Match the trimmed source line, not a count per folder. A moved or duplicate
-- launch must be reviewed, even if the number of compiler calls stays constant.
local function starter(line)
    local s = line:lower()
    if s:match("^%s*%-%-") or s:match("^%s*function%s+[%w_]+%(") then return false end
    -- Skip declaration-only headers and literal-only table entries. Inline
    -- bodies and expressions can still contain real compiler calls.
    if s:match("^%s*local%s+function%s+[%w_]+%b()%s*$") or
       s:match("^%s*'[^']*'%s*,?%s*$") or s:match('^%s*"[^"]*"%s*,?%s*$') then return false end
    if s:match("%f[%w_]cargo%s*%(") or s:match("%f[%w_]rustc%s*%(")
        or s:match("%f[%w_]cargo%.invoke%s*%(") or s:match("%f[%w_]builder%.invoke%s*%(")
        or s:match("build%.cargo['\"]%)%.invoke%s*%(") then return true end
    for _, name in ipairs({"cargo", "rustc"}) do
        if s:match("getenv%s*%(%s*['\"]" .. name .. "['\"]") then return true end
        local assigned = s:match("=%s*['\"]([^'\"]+)['\"]%s*$")
        if assigned and path.filename(assigned):gsub("%.exe$", "") == name then return true end
        for _, call in ipairs({"runv", "iorunv", "execv", "openv", "run", "exec", "iorun", "invoke", "checked", "version", "capture"}) do
            local args = s:match("%f[%w_]" .. call .. "%s*%((.*)")
            if args then
                -- A Git object path containing .cargo is not an executable.
                args = args:gsub("%.cargo/", "")
                if args:match("%f[%w_]" .. name .. "%f[^%w_]") or args:match("env%.compiler%f[^%w_]") then return true end
            end
        end
    end
    return false
end

function check(ctx, spec, files)
    if spec.commands then
        for _, cmd in ipairs(spec.commands) do assert(starter(cmd), "missed compiler start " .. cmd) end
        for _, cmd in ipairs(spec.ignored) do assert(not starter(cmd), "misclassified " .. cmd) end
        return
    end
    local data = import("tools.pipeline.core.data", {rootdir = ctx.root, anonymous = true})
    local inventory = data.read(path.join(ctx.suite_dir, "starts.json"))
    local expected, failures = {}, {}
    for file, lines in pairs(inventory) do
        for _, line in ipairs(lines) do
            local key = file .. ": " .. line
            assert(not expected[key], "duplicate expected launch " .. key)
            expected[key] = true
        end
    end
    assert(not table.empty(expected) and spec.extension == ".lua" and #files > 0)
    for _, file in ipairs(files) do
        local applicable = false
        for _, root in ipairs(spec.roots) do
            if file == root or file:sub(1, #root + 1) == root .. "/" then applicable = true end
        end
        if applicable and file:sub(-#spec.extension) == spec.extension then
            for line in io.readfile(path.join(ctx.root, file)):gmatch("[^\r\n]+") do
                if starter(line) then
                    local key = file .. ": " .. line:match("^%s*(.-)%s*$")
                    if not expected[key] then table.insert(failures, "unlisted " .. key) end
                    expected[key] = nil
                end
            end
        end
    end
    for key in pairs(expected) do table.insert(failures, "unused " .. key) end
    table.sort(failures)
    assert(#failures == 0, table.concat(failures, "\n"))
end
