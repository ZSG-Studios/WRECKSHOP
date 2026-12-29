-- Cargo announces the harness on stderr, then emits the libtest transcript
-- on stdout. Preserve both streams and require ordered stdout receipts.
local function canonical(ctx, name)
    local result = path.absolute(name, ctx.root):gsub("\\", "/")
    local backend = import("tools.pipeline.backends." .. ctx.host .. ".launch", {rootdir=ctx.root,anonymous=true})
    return backend.canonical(result)
end

local function artifact(ctx, batch, target, suffix, harness, output)
    local image = canonical(ctx, harness)
    local leaf = path.filename(harness)
    local unit = leaf:match("^wreckshop%-([0-9a-f]+)" .. suffix:gsub("%.", "%%.") .. "$")
    assert(unit and #unit == 16, "Unexpected selected Rust test harness name")
    local parent = canonical(ctx, path.directory(image))
    assert(parent == canonical(ctx, path.join(target, "debug/deps")),
           "Selected Rust test harness does not belong to the declared Cargo outputs.")
    assert(output and output.target.name == "wreckshop" and #output.target.kind == 1 and
           output.target.kind[1] == "bin" and canonical(ctx, output.target.src_path) == canonical(ctx, "game/main.rs") and
           canonical(ctx, output.executable) == image, "Cargo artifact does not match the selected Rust harness")
    local features = {}
    for name in batch.features:gmatch("[^,]+") do table.insert(features, name) end
    if batch.role == "incompatible-client" then table.insert(features, "client") end
    table.sort(features)
    table.sort(output.features)
    assert(table.concat(output.features, "|") == table.concat(features, "|"), "Cargo role features differ")
    assert(os.isfile(image) and not os.islink(image) and os.filesize(image) > 0, "Missing or empty Rust test harness")
    return {image = image, sha256 = hash.sha256(image):upper()}
end

function confirm(ctx, data, batch, target, suffix, stdout, stderr)
    local harness, output, built, running, summary
    local passed, observed = 0, {}
    local count = #batch.cases
    for line in stderr:gmatch("[^\r\n]+") do
        if line:match("^%s*Running%s+") then
            local source, binary = line:match("^%s*Running%s+unittests%s+(%S+) %((.+)%)%s*$")
            assert(not harness and source and (source:gsub("\\", "/") == "game/main.rs" or source == "main.rs"),
                   "Expected exactly one wreckshop unit test harness header.")
            harness = binary
        end
    end
    assert(harness, "Missing wreckshop unit test harness header.")
    for line in stdout:gmatch("[^\r\n]+") do
        assert(not summary, "Selected Rust test receipt is out of order.")
        if line:match("^%s*{") then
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
        elseif line:match("^running ") then
            assert(built, "Missing successful Cargo build-finished before selected Rust tests")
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
    return artifact(ctx, batch, target, suffix, harness, output)
end
