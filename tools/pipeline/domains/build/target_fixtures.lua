-- Fixture writes are confined to the per-case directory allocated by suite.run.
function put(root, name, bytes)
    assert(not path.is_absolute(name) and not name:find("..", 1, true), "nonlocal fixture path")
    local file = path.join(root, name)
    os.mkdir(path.directory(file))
    assert(not os.islink(file), "linked fixture " .. name)
    io.writefile(file, bytes or "fixture")
    return file
end

function with_cleanup(action, cleanup)
    local failure, cleanup_failure
    try {action, catch {function(err) failure = tostring(err) end}}
    try {cleanup, catch {function(err) cleanup_failure = tostring(err) end}}
    if failure and cleanup_failure then
        raise("%s\nfixture cleanup: %s", failure, cleanup_failure)
    end
    if failure or cleanup_failure then raise("%s", failure or cleanup_failure) end
end

local fixture_readers = {}

function linked(ctx, case_dir, dir, location, witness, action, displaced_link)
    assert(not ctx.cancelled or not ctx.cancelled(), "cancelled before directory link fixture")
    assert(not os.exists(location) and not os.islink(location) and os.isdir(dir) and
           not os.islink(dir), "bad link fixture")
    local original = path.join(dir, witness)
    local bytes = io.readfile(original, {encoding = "binary"})
    assert(bytes, "missing directory link fixture witness")
    local backend
    if ctx.host == "windows" then
        local owner = assert(ctx.work_dir, "missing target suite fixture owner")
        local reader = fixture_readers[owner]
        if not reader then
            local bridge = import("tools.pipeline.domains.build.lifecycle_bridge", {rootdir=ctx.root})
            local receipt, digest
            reader, receipt, digest = bridge.prepare_fixture_target_reader(ctx)
            fixture_readers[owner] = reader
            print("fixture-target receipt %s %s", digest, receipt)
        end
        backend = import("tools.pipeline.backends.windows.ancestry_fixture", {
            rootdir=ctx.root, anonymous=true})
        backend = backend.with_target_reader(reader)
        case_dir, dir, location = path.normalize(case_dir), path.normalize(dir), path.normalize(location)
    end
    with_cleanup(function()
        assert(not ctx.cancelled or not ctx.cancelled(), "cancelled before fixture link creation")
        if backend then backend.build_target_junction(case_dir, dir, location)
        else os.ln(dir, location) end
        assert(os.islink(location) and os.isdir(location), "directory link fixture unavailable")
        assert(io.readfile(path.join(location, witness), {encoding = "binary"}) == bytes,
               "directory link fixture witness changed")
        assert(not ctx.cancelled or not ctx.cancelled(), "cancelled after fixture link creation")
        action()
    end, function()
        local linked_path = os.islink(location) and location or (displaced_link and displaced_link())
        if linked_path then
            if backend then backend.remove_build_target_junction(case_dir, dir, path.normalize(linked_path))
            else os.rm(linked_path) end
            assert(not os.islink(linked_path) and not os.exists(linked_path), "directory link fixture remains")
        end
        assert(io.readfile(original, {encoding = "binary"}) == bytes, "directory link target changed")
    end)
end

function refuse(action, ...)
    local failure
    try {
        action,
        catch {function(err) failure = tostring(err) end}
    }
    assert(failure, "expected refusal")
    for _, message in ipairs({...}) do
        if failure:find(message, 1, true) then return failure end
    end
    raise("unexpected refusal: %s", failure)
end

function equal(actual, expected)
    table.sort(actual); table.sort(expected)
    assert(#actual == #expected and table.concat(actual, "\n") == table.concat(expected, "\n"),
           "expected [" .. table.concat(expected, ", ") .. "], observed [" .. table.concat(actual, ", ") .. "]")
end

-- Recover detailed differences independently of the installer's short refusal.
function differences(files, dir, pin)
    if os.islink(dir) then return {"link ."} end
    if not os.isdir(dir) then return {"missing folder"} end
    local record = path.join(dir, ".record")
    if not os.isfile(record) then return {"unrecorded"} end
    local original, findings, marker = {}, {}, nil
    for line in io.readfile(record):gmatch("[^\r\n]+") do
        if not marker then marker = line
        else
            local digest, name = line:match("^(%x+)  (.+)$")
            assert(digest and #digest == 64 and not original[name], "invalid fixture record")
            original[name] = digest
        end
    end
    if marker ~= pin then return {"other pins"} end
    local function walk(folder)
        for _, item in ipairs(os.filedirs(path.join(folder, "*"), {hidden = true})) do
            local name = path.relative(item, dir):gsub("\\", "/")
            if os.islink(item) then
                table.insert(findings, "link " .. name)
                for key in pairs(original) do
                    if key:sub(1, #name + 1) == name .. "/" then original[key] = nil end
                end
            elseif os.isdir(item) then walk(item)
            elseif name ~= ".record" then
                if not original[name] then table.insert(findings, "extra " .. name)
                elseif original[name] ~= files.file_hash(item) then table.insert(findings, "changed " .. name) end
                original[name] = nil
            end
        end
    end
    walk(dir)
    for name in pairs(original) do table.insert(findings, "missing " .. name) end
    return findings
end
