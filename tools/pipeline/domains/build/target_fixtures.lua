-- Fixture writes are confined to the per-case directory allocated by suite.run.
function put(root, name, bytes)
    assert(not path.is_absolute(name) and not name:find("..", 1, true), "nonlocal fixture path")
    local file = path.join(root, name)
    os.mkdir(path.directory(file))
    assert(not os.islink(file), "linked fixture " .. name)
    io.writefile(file, bytes or "fixture")
    return file
end

function linked(dir, location)
    assert(not os.exists(location) and os.isdir(dir), "bad link fixture")
    os.ln(dir, location)
    assert(os.islink(location) and os.isdir(location), "directory link fixture unavailable")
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
