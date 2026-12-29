-- Listing reads declarations only. Never load a coordinator or start Cargo.
local data = import("data", {rootdir = os.scriptdir(), anonymous = true})

-- Compatibility suite names can select the same Cargo test binary.
local harnesses = {
    ["client-inline"] = "client",
    ["worker-check"] = "worker",
    ["worker-trace"] = "worker"
}

local function claim(index, key, label, kind, errors)
    if index[key] then
        table.insert(errors, label .. " duplicates " .. kind .. " " .. key .. " from " .. index[key])
    else
        index[key] = label
    end
end

local function inspect(root, suite, row, label, targets, bodies, errors)
    local spec = data.read(path.join(suite.suite_dir, row.file))
    assert(data.is_object(spec) and spec.id == row.id, "invalid Rust case declaration")
    local profile = suite.name:match("^native%-rust%-(.+)$")
    local filter = spec.filter
    if suite.name == "launch-trial-rust" then
        assert(spec.role == "client" or spec.role == "server" or spec.role == "incompatible-client",
               "invalid Rust trial role")
        profile, filter = "trial-" .. spec.role, spec.test
    elseif suite.name == "native-world" then
        -- Graph and probe scenarios do not select a libtest item.
        if not spec.profile and not filter then return end
        assert(spec.profile == "world-lib" or spec.profile == "world-integration", "invalid world profile")
        profile = spec.profile
    end
    assert(type(filter) == "string" and filter:match("^[%w_:]+$"), "missing Rust selector")
    claim(targets, (harnesses[profile] or profile) .. "/" .. filter, label, "Rust target", errors)

    -- Role and package variants still require distinct physical files.
    local body = spec.body
    if body == nil then body = spec.source end
    assert(type(body) == "string" and body:match("^game/[%w_./%-]+%.rs$") and
           not body:find("//", 1, true) and not body:find("/%.") and not body:find("%./"),
           "missing or invalid Rust body path")
    claim(bodies, body:lower(), label, "Rust body", errors)
    local file = root
    for part in body:gmatch("[^/]+") do
        file = path.join(file, part)
        assert(not os.islink(file), "linked Rust body " .. body)
    end
    assert(os.isfile(file) and (os.filesize(file) or 0) > 0, "missing or empty Rust body " .. body)
end

function check(root, suites)
    local targets, bodies, errors = {}, {}, {}
    for _, suite in ipairs(suites) do
        if suite.name:match("^native%-rust%-.+") or suite.name == "launch-trial-rust" or
           suite.name == "native-world" then
            for _, row in ipairs(suite.cases) do
                local label = suite.name .. "/" .. row.id
                try {
                    function() inspect(root, suite, row, label, targets, bodies, errors) end,
                    catch { function(err)
                        table.insert(errors, label .. " " .. tostring(err):match("^[^\r\n]*"))
                    end }
                }
            end
        end
    end
    return errors
end
