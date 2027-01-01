local ordinary_full = {
    "tools/pipeline/domains/gameplay/plan/full.lua",
    "tools/pipeline/domains/daybreak/full_io.lua",
    "tools/pipeline/domains/gameplay/plan/display.json",
    "tools/pipeline/domains/daybreak/observations.lua",
    "tools/pipeline/domains/daybreak/native/src/full_data.rs"
}

local function check_sources(layout, ctx, files)
    for _, file in ipairs(files) do
        layout.source(ctx, file)
    end
end

function check(ctx, row, work_dir)
    local files = ctx.inventory.Files
    if #files == 0 then raise("Missing required source inventory") end

    for _, required in ipairs(ordinary_full) do
        local count = 0
        for _, file in ipairs(files) do
            if file == required then count = count + 1 end
        end
        if count ~= 1 then
            raise("Expected one ordinary Full source registration for %s, found %d", required, count)
        end
    end
    check_sources(ctx.layout, ctx, files)

    local protected = import("lib.lua.pcall", {anonymous = true})
    for index, omitted in ipairs(ordinary_full) do
        local fixture = {root = path.join(work_dir, "ordinary-full-missing-" .. index)}
        for _, file in ipairs(ordinary_full) do
            if file ~= omitted then
                local target = path.join(fixture.root, file)
                os.mkdir(path.directory(target))
                io.writefile(target, "inert source fixture")
            end
        end
        local ok, reason = protected(check_sources, ctx.layout, fixture, ordinary_full)
        local expected = "Missing source file: " .. omitted
        assert(not ok and tostring(reason):find(expected, 1, true), expected)
    end
    return true
end
