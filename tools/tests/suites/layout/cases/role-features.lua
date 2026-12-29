function check(ctx, row, work_dir)
    local l = ctx.layout
    local cargo = "\n" .. l.source(ctx, "game/Cargo.toml") .. "\n"
    for _, role in ipairs(ctx.inventory.Roles) do
        if role.State == "current" then
            local name = role.Id:gsub("([^%w_])", "%%%1")
            l.pattern(cargo, "\n" .. name .. "%s*=%s*%[", "game/Cargo.toml")
        end
    end
    l.pattern(cargo, '\ndefault%s*=%s*%[%s*"client"%s*%]%s*\n', "game/Cargo.toml")
    for name, file in pairs({stop = "game/server/sessions/mod.rs", authority = "game/server/mod.rs", simulation = "game/server/mod.rs"}) do
        l.pattern("\n" .. l.source(ctx, file), '\n#%[cfg%(feature = "server"%)%]\n[^\n]*%f[%w_]mod ' .. name .. ";", file)
    end
    return true
end
