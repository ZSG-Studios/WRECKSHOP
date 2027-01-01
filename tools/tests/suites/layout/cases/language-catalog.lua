-- Ask the public Xmake list entry point for both the whole catalog and each
-- selector. Never derive the observed CLI rows from the expected language list.
local function listed(ctx, language, fixture, dir)
    if ctx.cancelled() then raise("Catalog selection cancelled") end
    local args = {"ws", "-P", ctx.root}
    if language then table.insert(args, "--language=" .. language) end
    table.insert(args, "list")
    local text
    if fixture then
        local code, output = fixture.command(ctx, dir, language and {"--language=" .. language, "list"} or {"list"})
        assert(code == 0, "Isolated catalog listing failed")
        text = output
    else
        local build = import("tools.pipeline.domains.build.process", {rootdir = ctx.root, anonymous = true})
        text = build.guarded(ctx.host, function()
            local output = os.iorunv(os.programfile(), args, {curdir = ctx.root})
            return output
        end)
    end
    local names = {}
    for line in text:gmatch("[^\r\n]+") do
        local id = line:match("^([a-z][a-z0-9%-]*)%s") or line:match("^([a-z][a-z0-9%-]*)$")
        if not id then raise("Unrecognized language catalog row: %s", line) end
        table.insert(names, id)
    end
    return names
end

function check(ctx, row, work_dir)
    local file = path.join(ctx.root, "tools/pipeline/domains/build/catalog.json")
    local catalog = ctx.data.read(file)
    if catalog.schema ~= 1 then raise("Unsupported language catalog schema") end
    local ids = {}
    for _, target in ipairs(catalog.Targets) do table.insert(ids, target.Id) end
    local languages = ctx.inventory.Languages
    ctx.layout.same(languages, ids, "compiler catalog")
    local fixture, dir
    if ctx.slot then
        fixture = import("tools.pipeline.domains.verification.discovery.sandbox", {rootdir=ctx.root, anonymous=true})
        dir = fixture.checkout(ctx, work_dir)
    end
    ctx.layout.same(languages, listed(ctx, nil, fixture, dir), "Xmake list")
    for _, id in ipairs(languages) do
        ctx.layout.same({id}, listed(ctx, id, fixture, dir), "Xmake language " .. id)
    end
    return true
end
