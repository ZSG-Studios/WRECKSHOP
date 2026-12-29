-- Resolve each exact selector to the file compiled at its original module scope.
local modules = {
    ["runtime::launch::gameplay"] = "game/runtime/launch/gameplay.rs",
    ["runtime::launch::gameplay_entry"] = "game/runtime/launch/gameplay_entry.rs",
    ["runtime::launch::gameplay_entry::files"] = "game/runtime/launch/gameplay_files.rs",
    ["runtime::launch::gameplay_entry::fixture"] = "game/runtime/launch/gameplay_fixture.rs",
    ["runtime::launch::gameplay_entry::native"] = "game/runtime/launch/gameplay_native.rs",
    ["runtime::launch::gameplay_entry::wire"] = "game/runtime/launch/gameplay_wire.rs",
    ["shared::networking::gameplay"] = "game/shared/networking/gameplay.rs",
    ["client::play::input::receipt_tests"] = "game/client/play/input.rs",
    ["shared::trial::application"] = "game/shared/trial/application.rs",
    ["shared::trial::gameplay_input"] = "game/shared/trial/gameplay_input.rs",
    ["shared::trial::trial_ledger"] = "game/shared/trial/trial_ledger.rs",
    ["server::authority::trial_observer"] = "game/server/authority/trial_observer_tests.rs",
    ["server::live::gameplay"] = "game/server/live/gameplay.rs",
    ["server::live::trial_application"] = "game/server/live/trial_application.rs",
    ["server::live::observations::trial_writer_tests"] = "game/server/live/observations.rs"
}

local role_gate = {
    client = '#[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]',
    server = '#[cfg(feature = "server")]',
    ["incompatible-client"] = '#[cfg(feature = "test-incompatible-client")]'
}
local replay_gate = {
    client = '#[cfg(all(test, feature = "client", not(feature = "test-incompatible-client")))]',
    ["incompatible-client"] = '#[cfg(all(test, feature = "test-incompatible-client"))]'
}

local function read_source(ctx, relative, label)
    local file = path.join(ctx.root, relative)
    assert(os.isfile(file) and not os.islink(file) and os.filesize(file) > 0,
           label .. " missing source " .. relative)
    return (io.readfile(file):gsub("\r\n", "\n"))
end

function check(ctx, spec, label, physical)
    local prefix, name = spec.test:match("^(.+)::([%w_]+)$")
    local module = prefix:gsub("::tests$", "")
    local declaration = assert(modules[module], label .. " has no native source")
    local folder = declaration:gsub("([^/]+)%.rs$", "cases/%1/")
    local mapped
    local launch = module:match("^runtime::launch::")
    local variant = module == "client::play::input::receipt_tests" or
        (module == "shared::networking::gameplay" and name ~= "accepted_window_installs_one_game_after_registration")
    -- The original shared trial files remain the client units. Only their
    -- additional configurations live under a role directory.
    local replay = module == "shared::trial::gameplay_input"
    local shared = replay or name == "explicit_legs_bind_selected_version_and_segment_once"
    if launch then
        mapped = folder .. spec.id .. ".rs"
    else
        local scoped = variant or (shared and spec.role ~= "client")
        mapped = folder .. (scoped and spec.role .. "/" or "") .. name .. ".rs"
    end
    for key in pairs(spec) do
        assert(key == "id" or key == "role" or key == "test" or key == "source" or key == "declaration",
               label .. " unexpected declaration field " .. tostring(key))
    end
    assert(spec.source == mapped and spec.declaration == declaration, label .. " source differs from " .. mapped)
    assert(not physical[mapped], label .. " reuses " .. mapped)
    physical[mapped] = true
    local body = read_source(ctx, mapped, label)
    local test = "^%s*#%[test%]%s+fn%s+" .. name .. "%s*%(%s*%)%s*{%s*[^}%s]"
    local owner = read_source(ctx, declaration, label)
    local include = 'include!("' .. mapped:match("/(cases/.+)$") .. '");'
    local pos, last = owner:find(include, 1, true)
    assert(pos and not owner:find(include, last+1, true), label .. " missing or repeated include " .. mapped)
    assert(owner:sub(1,pos-1):match("\n[ \t]*$"), label .. " inactive include " .. mapped)
    local _, count = body:gsub("#%s*%[%s*test%s*%]", "")
    assert(count == 1 and body:find(test), label .. " expected exactly " .. spec.test .. " in " .. mapped)
    if launch or variant or shared or module == "shared::networking::gameplay" then
        local gate = owner:sub(1,pos-1):match("([^\n]+)\n[ \t]*$")
        local expected = (replay and replay_gate or role_gate)[spec.role]
        assert(gate and gate:trim() == expected, label .. " wrong feature gate for " .. mapped)
    end
end

-- A full reverse inventory spans the Launch modules and the case folders
-- they share with these suites. Read registrations without running siblings.
local siblings = {
    "native-rust-client-inline", "native-rust-server",
    "native-rust-trial-client", "native-rust-trial-server"
}

local function shared_files(ctx, data, physical)
    local registry = import("tools.pipeline.core.registry",{rootdir=ctx.root,anonymous=true})
    local pending, folders, extra = {}, {}, {}
    for relative in pairs(physical) do pending[relative] = ctx.name end
    for module, owner in pairs(modules) do
        local folder = owner:gsub("([^/]+)%.rs$", "cases/%1")
        local launch = module:match("^runtime::launch::") ~= nil
        folders[folder] = launch and "launch" or "shared"
        if launch then
            local label = ctx.name .. " [" .. owner .. "]"
            assert(not read_source(ctx,owner,label):find("#%s*%[%s*test%s*%]"), label .. " unexpected inline test")
        end
    end

    -- Start with the manifests so missing siblings and duplicate ownership
    -- cannot disappear from the inventory by being absent on disk.
    for _, sibling in ipairs(siblings) do
        local dir = path.join(ctx.root,"tools/tests/suites",sibling)
        local manifest = registry.read(dir)
        extra[path.join(dir,"suite.json")] = manifest.manifest_digest
        for _, row in ipairs(manifest.cases) do
            local label = sibling .. "/" .. row.id
            assert(not ctx.cancelled(), label .. " inventory cancelled")
            local file = path.join(dir,row.file)
            local digest = hash.sha256(file)
            local spec = data.read(file)
            assert(data.is_object(spec) and type(spec.source) == "string" and type(spec.filter) == "string",
                   label .. " missing native registration")
            local relative = spec.source
            local folder = relative:match("^(game/.+/cases/[%w_]+)/")
            if folders[folder] then
                local name = relative:match("/([%w_]+)%.rs$")
                assert(folders[folder] == "shared" and not pending[relative] and name and
                       spec.id == row.id and row.id == name:gsub("_","-") and
                       spec.filter:match("::([%w_]+)$") == name and hash.sha256(file) == digest,
                       label .. " invalid or duplicate case " .. relative)
                pending[relative] = label
                extra[file] = digest
            end
        end
    end
    for folder in pairs(folders) do
        for _, item in ipairs(os.files(path.join(ctx.root,folder,"**.rs"))) do
            local relative = path.relative(item,ctx.root):gsub("\\","/")
            assert(not ctx.cancelled(), ctx.name .. " inventory cancelled")
            assert(pending[relative] and not os.islink(item) and os.filesize(item) > 0,
                   ctx.name .. " missing or unregistered case " .. relative)
            if not physical[relative] then extra[item] = hash.sha256(item) end
            pending[relative] = nil
        end
    end
    for relative, owner in pairs(pending) do raise("%s missing physical case %s", owner, relative) end
    return extra
end

-- The master pins selected Launch bodies and parents. Bind additional shared
-- inputs at suite entry and again after the last native receipt.
function inventory(ctx, data, physical)
    local before = shared_files(ctx,data,physical)
    return function()
        local after = shared_files(ctx,data,physical)
        for file, digest in pairs(before) do
            assert(after[file] == digest, ctx.name .. " changed shared input " .. file)
            after[file] = nil
        end
        for file in pairs(after) do raise("%s added shared input %s", ctx.name, file) end
    end
end
