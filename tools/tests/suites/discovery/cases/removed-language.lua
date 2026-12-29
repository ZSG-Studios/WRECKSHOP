function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local inv = import("domains.verification.discovery.inventory", {rootdir = base, anonymous = true})
    local box = import("domains.verification.discovery.sandbox", {rootdir = base, anonymous = true})
    local dir = box.checkout(ctx, work_dir)
    box.selectors(dir)
    local inventory = f.load(ctx)
    local original = f.find(inventory.Packages, "movement-rust")
    local reasons = {}
    for _, language in ipairs({"javascript", "typescript"}) do
        local item = table.copy(original)
        item.Id, item.Language, item.Path = "movement-" .. language, language, "addons/" .. language .. "/movement"
        f.copy(path.join(dir, original.Path), path.join(dir, item.Path))
        local file = path.join(dir, item.Path, "addon.toml")
        f.replace(file, original.Id, item.Id)
        f.replace(file, 'language = "rust"', 'language = "' .. language .. '"')
        table.insert(inventory.Packages, item)
        table.insert(reasons, "inventory: unknown language " .. language .. " for package " .. item.Id)
    end
    f.expect(inv.packages(dir, inventory), reasons)
    local status, listing = box.command(ctx, dir, {"list"})
    assert(status == 0 and listing:find("rust", 1, true), listing)
    local luau_status, luau_listing = box.command(ctx, dir, {"--language=luau", "list"})
    assert(luau_status == 0 and luau_listing:find("luau  Luau  luau-compile  luau", 1, true), luau_listing)
    for _, language in ipairs({"javascript", "typescript"}) do
        assert(not listing:lower():find(language, 1, true), "removed language listed: " .. language)
        local code, log = box.command(ctx, dir, {"--language=" .. language, "list"})
        assert(code ~= 0 and log:find("Unknown language '" .. language .. "'", 1, true), log)
        box.unknown(ctx, dir, "movement-" .. language, true)
    end
    return true
end
