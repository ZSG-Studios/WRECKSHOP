-- Shared utilities for disposable discovery copies. No mutation of the source tree.
function load(ctx)
    local data = import("core.data", {rootdir = path.join(ctx.root, "tools/pipeline"), anonymous = true})
    return data.read(path.join(ctx.root, "tools/tests/expected.json"))
end

function find(rows, id)
    local found
    for _, item in ipairs(rows) do
        if item.Id == id then
            assert(not found, "duplicate inventory record " .. id)
            found = item
        end
    end
    assert(found, "missing inventory record " .. id)
    return found
end

function append(items, additions)
    for _, item in ipairs(additions) do table.insert(items, item) end
    return items
end

function compare(expected, executed)
    if #executed == 0 then return {"results: no cases executed"} end
    local want, got, problems = {}, {}, {}
    for _, id in ipairs(expected) do want[id] = (want[id] or 0) + 1 end
    for _, id in ipairs(executed) do got[id] = (got[id] or 0) + 1 end
    for id, n in pairs(got) do
        if not want[id] then table.insert(problems, "results: unexpected case " .. id)
        elseif n > want[id] then table.insert(problems, "results: duplicate case " .. id) end
    end
    for id, n in pairs(want) do
        if (got[id] or 0) < n then table.insert(problems, "results: missing case " .. id) end
    end
    return problems
end

function expect(actual, expected)
    table.sort(actual)
    table.sort(expected)
    local message = "expected [" .. table.concat(expected, " | ") .. "], observed [" .. table.concat(actual, " | ") .. "]"
    assert(#actual == #expected, message)
    for i, item in ipairs(actual) do assert(expected[i] == item, message) end
    return true
end

function write(file, bytes)
    os.mkdir(path.directory(file))
    io.writefile(file, bytes, {encoding = "binary"})
end

function replace(file, old, new)
    local text = io.readfile(file, {encoding = "binary"})
    local first, last = text:find(old, 1, true)
    assert(first, "fixture edit did not match " .. file .. " (" .. old .. ")")
    write(file, text:sub(1, first - 1) .. new .. text:sub(last + 1))
end

function copy(src, dest)
    assert(os.isfile(src) or os.isdir(src), "missing fixture source " .. src)
    assert(not os.exists(dest), "fixture destination exists " .. dest)
    os.mkdir(path.directory(dest))
    os.cp(src, dest)
end

-- Keep the parent lease for tool resolution. Fixture children get their own
-- project and caches and never enter the primary workspace from a slot.
function request(ctx)
    return {root=ctx.root, host=ctx.host, target=ctx.target, host_arch=ctx.host_arch, target_arch=ctx.target_arch,
            command=ctx.slot and "layout" or "doctor", offline=true, inputs={}, cancelled=ctx.cancelled,
            slot=ctx.slot, job=ctx.job, slot_driver=ctx.slot_driver, data_root=ctx.data_root, phase=ctx.phase}
end

function checkout(ctx, work, inputs)
    local dir = path.join(work, "src")
    assert(not os.exists(dir), "discovery work directory has been reused")
    os.mkdir(dir)
    for _, name in ipairs(inputs) do
        if ctx.cancelled() then raise("discovery copy cancelled") end
        copy(path.join(ctx.root, name), path.join(dir, name))
    end
    return dir
end
