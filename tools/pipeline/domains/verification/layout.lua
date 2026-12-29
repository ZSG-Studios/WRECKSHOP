-- Shared source assertions. Compatibility adapters are read only as source text.
function source(ctx, file)
    local location = path.join(ctx.root, file)
    if not os.isfile(location) then raise("Missing source file: %s", file) end
    local text = io.readfile(location)
    if not text or #text == 0 then raise("Empty source file: %s", file) end
    return (text:gsub("\r\n", "\n"))
end

function contains(text, token, file)
    if not text:find(token, 1, true) then raise("Expected %s in %s", token, file) end
end

function pattern(text, expected, file)
    if not text:find(expected) then raise("Unexpected contents in %s (expected %s)", file, expected) end
end

function current(suites, id)
    local found
    for _, suite in ipairs(suites) do
        if suite.Id == id then
            if found then raise("Duplicate suite %s", id) end
            found = suite
        end
    end
    if not found or found.State ~= "current" then raise("Missing current suite %s", id) end
    return found
end

function unique(names, label)
    local seen = {}
    for _, name in ipairs(names) do
        if type(name) ~= "string" or name == "" or seen[name] then
            raise("Invalid or duplicate %s: %s", label, tostring(name))
        end
        seen[name] = true
    end
    return seen
end

function same(expected, actual, label)
    if #expected == 0 or #actual == 0 then raise("Missing %s inventory", label) end
    local wanted = unique(expected, label)
    unique(actual, label)
    for _, item in ipairs(actual) do
        if not wanted[item] then raise("Unexpected %s: %s", label, item) end
        wanted[item] = nil
    end
    for name in pairs(wanted) do raise("Missing %s: %s", label, name) end
end

function relative(file, root)
    return (path.relative(file, root):gsub("\\", "/"))
end

-- The task menu, option binding and command dispatch have different owners.
-- Never infer a working route from the presence of a name in the Xmake help.
function dispatch(ctx)
    local entry = source(ctx, "tools/pipeline/core/entry.lua")
    contains(entry, 'import("commands"', "core.entry")
    contains(entry, "commands.route(ctx, flags, subject, legacy_linux)", "core.entry")
    return source(ctx, "tools/pipeline/core/commands.lua")
end

function command_options(ctx)
    return import("core.command_options", {rootdir = path.join(ctx.root, "tools/pipeline"), anonymous = true})
end

-- Exercise only the pure argument contract, without invoking a live command.
function refused(options, command, flags, subject, reason)
    local message
    try {
        function() options.check_live(command, flags, subject) end,
        catch {function(err) message = tostring(err) end}
    }
    if not message or not message:find(reason, 1, true) then
        raise("Expected %s to reject %s, got %s", command, reason, message or "success")
    end
end
