-- Select one exact Cargo test artifact before executing its libtest binary.
local function canonical(ctx, name)
    local result = path.absolute(name, ctx.root):gsub("\\", "/")
    local backend = import("tools.pipeline.backends." .. ctx.host .. ".launch", {rootdir=ctx.root,anonymous=true})
    return backend.canonical(result)
end

local function verify_path(ctx, name, target)
    local image = canonical(ctx, name)
    local root = canonical(ctx, target)
    local current = path.directory(image)
    while current ~= root do
        assert(os.isdir(current) and not os.islink(current), "Linked or missing trial harness directory")
        local parent = path.directory(current)
        assert(parent and parent ~= current, "Trial harness escaped its Cargo target")
        current = parent
    end
    assert(os.isdir(root) and not os.islink(root), "Linked or missing trial Cargo target")
    assert(os.isfile(image) and not os.islink(image) and os.filesize(image) > 0, "Missing or empty Rust test harness")
end

function verify_image(ctx, harness, target)
    verify_path(ctx, harness.image, target)
    assert(hash.sha256(harness.image):upper() == harness.sha256, "Selected trial harness changed")
end

local function artifact(ctx, batch, target, suffix, output)
    assert(path.is_absolute(output.executable), "Missing absolute Cargo-selected harness")
    local original = path.normalize(output.executable)
    local image = canonical(ctx, original)
    local leaf = path.filename(output.executable)
    local unit = leaf:match("^wreckshop%-([0-9a-f]+)" .. suffix:gsub("%.", "%%.") .. "$")
    assert(unit and #unit == 16, "Unexpected selected Rust test harness name")
    local parent = path.directory(image)
    local deps = canonical(ctx, path.join(target, "debug/deps"))
    local out = canonical(ctx, path.join(target, "debug/build/wreckshop", unit, "out"))
    assert(parent == deps or parent == out,
           "Selected Rust test harness does not belong to the declared Cargo outputs.")
    verify_path(ctx, original, target)
    assert(output.target.name == "wreckshop" and #output.target.kind == 1 and
           output.target.kind[1] == "bin" and canonical(ctx, output.target.src_path) == canonical(ctx, "game/main.rs") and
           canonical(ctx, output.manifest_path) == canonical(ctx, "game/Cargo.toml"),
           "Cargo artifact does not match the selected Rust harness")
    local features = {}
    for name in batch.features:gmatch("[^,]+") do table.insert(features, name) end
    if batch.role == "incompatible-client" then table.insert(features, "client") end
    table.sort(features)
    table.sort(output.features)
    assert(table.concat(output.features, "|") == table.concat(features, "|"), "Cargo role features differ")
    return {image = original, sha256 = hash.sha256(original):upper()}
end

function select(ctx, data, batch, target, suffix, stdout)
    local output, built
    for line in stdout:gmatch("[^\r\n]+") do
        assert(not built, "Unexpected Cargo output after build-finished")
        local entry = data.decode(line, "Cargo output")
        assert(type(entry.reason) == "string" and entry.reason ~= "", "Missing Cargo message reason")
        if entry.reason == "build-finished" then
            assert(output and entry.success == true, "Missing selected Rust artifact or unsuccessful Cargo build")
            built = true
        elseif entry.reason == "compiler-artifact" and entry.profile.test == true and type(entry.executable) == "string" then
            assert(not output, "Repeated or displaced Cargo artifact")
            output = entry
        end
    end
    assert(built, "Missing successful Cargo build-finished")
    return artifact(ctx, batch, target, suffix, output)
end

function confirm(ctx, batch, stdout)
    local running, summary
    local passed, observed = 0, {}
    local count = #batch.cases
    for line in stdout:gmatch("[^\r\n]+") do
        assert(not summary, "Selected Rust test receipt is out of order.")
        if line:match("^running ") then
            assert(not running and line == "running " .. count .. (count == 1 and " test" or " tests"),
                   "Selected Rust test running count differs.")
            running = true
        elseif line:match("^test result:") then
            local expected = "^test result: ok%. " .. count ..
                " passed; 0 failed; 0 ignored; 0 measured; %d+ filtered out; finished in "
            assert(running and passed == count and (line:match(expected .. "%d+%.%d+s$") or line:match(expected .. "%d+s$")),
                   "Selected Rust test terminal summary differs.")
            summary = true
        elseif line:match("^test ") then
            local name = line:match("^test ([%w_:]+) %.%.%. ok$")
            assert(running and name and batch.by_name[name] and not observed[name],
                   "Selected Rust test output contains a skipped, duplicate or unexpected test")
            observed[name] = true
            passed = passed + 1
        elseif line:match("^%s*Running%s+") then
            raise("Unexpected additional Rust test harness header")
        elseif line:find("%S") then
            raise("Unexpected selected Rust test output. See the retained process log.")
        end
    end
    for _, entry in ipairs(batch.cases) do
        assert(observed[entry.test], ctx.name .. "/" .. entry.id .. " [" .. entry.file .. "] missing " ..
               entry.test .. " in " .. entry.source)
    end
    assert(summary, "Missing selected Rust test terminal summary.")
    return true
end
