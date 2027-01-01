-- Cargo selects the exact harness. Check that its registration also names
-- the unique test item included at the original module scope.
local panic_test = "server::live::timing::tests::rejects_origin_without_a_committed_tick"

local function signature(row, name)
    local attributes = "#%[test%]%s+"
    if row.filter == panic_test then
        attributes = attributes .. '#%[should_panic%(expected = "H11 start has debt"%)%]%s+'
    end
    local result = row.group == "lifecycle" and "%->%s*io::Result<%(%)>%s*" or ""
    return attributes .. "fn%s+" .. name .. "%s*%(%s*%)%s*" .. result .. "{"
end

local function read(ctx, relative)
    local file = path.join(ctx.root, relative)
    assert(os.isfile(file) and not os.islink(file), "Missing or linked Rust source " .. relative)
    return assert(io.readfile(file, {encoding="binary"}), "Unreadable Rust source " .. relative)
end

local function once(text, pattern)
    local pos, last = text:find(pattern)
    if last and not text:find(pattern, last + 1) then return pos end
end

local contact_presenter = "contact-denial-decoded-originals-select-typed-presenters"

local contact_gates = {
    ["client-inline"] = '#[cfg(any(feature = "client", not(feature = "server")))]',
    server = '#[cfg(all(feature = "server", not(feature = "client")))]'
}

-- The same selector is built under different feature sets in two suites.
-- Bind the role-specific file and the actual gate on the include together.
local function include_path(row, profile, stem, tail, name)
    local leaf, gate = name .. ".rs"
    if row.group == "deadline-fixtures" and row.source:find("^game/runtime/cases/supervisor/") then
        assert(profile == "server" and row.windows_only and
               row.filter == "runtime::supervisor::tests::" .. name,
               "Wrong worker launch fixture identity " .. row.source)
        gate = '#[cfg(all(feature = "server", not(feature = "client"), windows, target_arch = "x86_64", debug_assertions, not(any(feature = "gameplay-trial", feature = "test-incompatible-client"))))]'
    elseif row.id == contact_presenter then
        assert(
            profile == "client-inline"
                and row.source == "game/runtime/launch/cases/contact_denial_startup/" .. contact_presenter .. ".rs"
                and row.filter == "runtime::launch::contact_denial_startup::tests::contact_denial_decoded_originals_select_typed_presenters",
            "Wrong contact presenter identity " .. row.source
        )
        leaf, gate = contact_presenter .. ".rs", '#[cfg(feature = "client")]'
    elseif stem == "tests" and row.source:find("^game/runtime/bindings/live/cases/tests/") then
        -- Both packages compile the same private bindings module.
        local package_name = ({["client-inline"]="wreckshop", ["worker-check"]="wreckshop-worker"})[profile]
        assert(package_name and tail == package_name .. "/" .. leaf,"Wrong bindings package " .. row.source)
        return 'include!%(%s*concat!%(%s*"cases/tests/"%s*,%s*env!%("CARGO_PKG_NAME"%)%s*,%s*"/' ..
               name .. '%.rs"%s*%)%s*%)%s*;'
    elseif stem == "contact_denial_startup" then
        gate = assert(contact_gates[profile], "Wrong contact role " .. row.source)
        leaf = (profile == "server" and "server-" or "") .. row.id .. ".rs"
    elseif stem == "wire" then
        assert(profile == "client" or profile == "server", "Wrong wire role " .. row.source)
        gate = '#[cfg(feature = "' .. profile .. '")]'
        if profile == "server" then leaf = "server/" .. leaf end
    end
    assert(tail == leaf, "Wrong native role or filename " .. row.source)
    local relative = row.source:match("/cases/(.+)$")
    return 'include!%(%s*"cases/' .. relative:gsub("([%.%-])", "%%%1") .. '"%s*%)%s*;', gate
end

function parent(source)
    local owner, relative = source:match("^(game.-)/cases/(.+)$")
    assert(owner, "Expected a physical Rust test in cases/ for " .. source)
    local stem, tail = relative:match("^([%w_]+)/(.+)$")
    if not stem then stem, tail = "mod", relative end
    return owner .. "/" .. stem .. ".rs", stem, tail
end

function check(ctx, row, profile)
    local name = row.filter:match("([%w_]+)$")
    assert(name and row.id == name:gsub("_","-"), "Wrong native test identity " .. row.id)
    local file, stem, tail = parent(row.source)
    local body, coordinator = read(ctx, row.source), read(ctx, file)
    local include, gate = include_path(row, profile, stem, tail, name)
    local pos = once(coordinator, include)
    assert(once(body, "#%[test%]") and body:find(signature(row, name)) and pos,
           "Expected one Rust test and one module include for " .. row.filter .. " in " .. row.source)
    if gate then
        local previous = coordinator:sub(1, pos - 1):match("([^\r\n]+)\r?\n[ \t]*$")
        assert(previous and previous:trim() == gate, "Wrong feature gate for " .. row.source)
    end
    local files = import("tools.pipeline.domains.build.files", {rootdir=ctx.root, anonymous=true})
    return file, files.digest(coordinator), files.digest(body)
end
