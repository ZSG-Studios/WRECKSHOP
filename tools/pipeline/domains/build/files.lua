local bytes = import("core.base.bytes")
local json = import("core.base.json")

-- Reject linked ancestors before creating receipts, claims or published files.
function directory(folder)
    local parent = path.directory(folder)
    if parent and os.host() == "windows" and parent:match("^%a:$") and path.is_absolute(folder) then
        parent = parent .. "/"
    end
    if parent and parent ~= folder and #parent < #folder and #parent > 0 then directory(parent) end
    assert(not os.islink(folder), "linked build output " .. folder)
    if not os.isdir(folder) then os.mkdir(folder) end
end

function digest(text)
    assert(type(text) == "string", "missing digest input bytes")
    -- Xmake rejects zero-length byte buffers.
    if text == "" then return "E3B0C44298FC1C149AFBF4C8996FB92427AE41E4649B934CA495991B7852B855" end
    return hash.sha256(bytes(text)):upper()
end

function file_hash(file)
    assert(os.isfile(file) and not os.islink(file), "missing or linked input " .. file)
    return hash.sha256(file):upper()
end

function entries(root)
    assert(os.isdir(root) and not os.islink(root), "missing or linked folder " .. root)
    local result = {}
    local function walk(dir)
        for _, f in ipairs(os.files(path.join(dir, "*"), {hidden = true})) do
            assert(not os.islink(f), "linked input " .. f)
            table.insert(result, path.relative(f, root):gsub("\\", "/") .. "")
        end
        for _, child in ipairs(os.dirs(path.join(dir, "*"), {hidden = true})) do
            assert(not os.islink(child), "linked directory " .. child)
            walk(child)
        end
    end
    walk(root)
    table.sort(result)
    return result
end

function snapshot(root, inputs)
    local result = {}
    for _, name in ipairs(inputs) do
        local location = path.join(root, name)
        if os.isdir(location) then
            for _, file in ipairs(entries(location)) do
                result[name .. "/" .. file] = file_hash(path.join(location, file))
            end
        else
            result[name] = file_hash(location)
        end
    end
    return result
end

function fingerprint(snapshot)
    local keys, lines = {}, {}
    for key in pairs(snapshot) do table.insert(keys, key) end
    table.sort(keys)
    for _, key in ipairs(keys) do table.insert(lines, snapshot[key] .. "  " .. key) end
    assert(#keys > 0, "no fingerprint inputs")
    return digest(table.concat(lines, "\n"))
end

function unique(dir)
    directory(dir)
    local name = path.join(dir, hash.uuid4():gsub("%-", ""):lower())
    assert(not os.exists(name), "output already present")
    os.mkdir(name)
    return name
end

function exclusive(file, action, on_released)
    directory(path.directory(file))
    assert(not os.islink(file), "linked build claim")
    local lock = io.openlock(file)
    local held, failure, result
    try {
        function ()
            held = lock:trylock()
            assert(held, "build output is already owned " .. file)
            result = action()
        end,
        catch {function (err) failure = tostring(err) end}
    }
    local unlocked, closed, release_error
    if held then
        try {
            function ()
                lock:unlock()
                unlocked = true
            end,
            catch {function (err) release_error = tostring(err) end}
        }
    end
    try {
        function ()
            lock:close()
            closed = true
        end,
        catch {function (err)
            release_error = release_error and (release_error .. "; " .. tostring(err)) or tostring(err)
        end}
    }
    if not closed or (held and not unlocked) then
        local original = failure and ("; original failure: " .. failure) or ""
        raise("Could not settle build output lock %s: %s%s", file, release_error or "unknown lock error", original)
    end
    if held and on_released then on_released(failure) end
    if failure then raise("%s", failure) end
    return result
end

function publish(source, destination, expected)
    assert(file_hash(source) == expected, "staged bytes changed " .. source)
    assert(not os.islink(destination) and not os.isdir(destination), "invalid publication destination")
    directory(path.directory(destination))
    local pending = destination .. "." .. hash.uuid4() .. ".new"
    os.cp(source, pending)
    assert(file_hash(pending) == expected, "publication copy changed")
    os.mv(pending, destination)
    assert(file_hash(destination) == expected, "published bytes differ " .. destination)
end

function write_record(file, record)
    directory(path.directory(file))
    local temp = file .. "." .. hash.uuid4() .. ".new"
    json.savefile(temp, record)
    assert(not os.islink(file) and not os.isdir(file), "invalid record destination")
    os.mv(temp, file)
end

-- The caller holds the product lock. Check the complete set before the first
-- replacement and retain the previous bytes if a later publication fails.
function publish_set(rows,work,verify)
    local rollback = unique(work)
    for i,item in ipairs(rows) do
        local file = item.destination
        assert(file_hash(item.source) == item.sha256, "staged image changed")
        directory(path.directory(file))
        assert(not os.islink(file) and not os.isdir(file), "invalid build destination")
        if os.isfile(file) then
            item.before = file_hash(file)
            item.backup = path.join(rollback,tostring(i))
            os.cp(file,item.backup)
            assert(item.before == file_hash(item.backup),"prior image changed during capture")
        end
    end
    local failure,started = nil,0
    try {
        function ()
            for i,item in ipairs(rows) do
                local file = item.destination
                assert((not item.before and not os.exists(file)) or (item.before and file_hash(file)==item.before),
                       "concurrent build publication")
                started = i
                publish(item.source,file,item.sha256)
            end
            if verify then verify() end
        end,
        catch {function (err) failure=tostring(err) end}
    }
    if failure then
        for i=started,1,-1 do
            local item = rows[i]
            local file = item.destination
            if os.isfile(file) and not os.islink(file) and file_hash(file) == item.sha256 then
                os.mv(file,path.join(rollback,tostring(i)..".rejected"))
            end
            if item.backup and not os.exists(file) and not os.islink(file) then os.mv(item.backup,file) end
        end
        raise("%s (prior images retained under %s)",failure,rollback)
    end
    for _,item in ipairs(rows) do
        if item.backup and file_hash(item.backup) == item.before then os.rm(item.backup) end
    end
end
