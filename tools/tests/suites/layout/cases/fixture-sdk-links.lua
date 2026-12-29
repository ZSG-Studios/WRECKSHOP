local function sdk_link(ctx, source, target)
    return (path.relative(path.join(ctx.root, target), path.join(ctx.root, source)):gsub("\\", "/"))
end

function check(ctx, row, work_dir)
    local l = ctx.layout
    for _, package in ipairs(ctx.inventory.Packages) do
        if package.State == "current" then
            local source = package.Path .. "/" .. package.Shared .. "/"
            if package.Language == "c" or package.Language == "cpp" then
                local file = source .. "bridge." .. package.Language
                local header = sdk_link(ctx, source, "sdk/abi/abi.h"):gsub("(%W)", "%%%1")
                l.pattern("\n" .. l.source(ctx, file), '\n%s*#include%s+"' .. header .. '"', file)
            elseif package.Language == "csharp" then
                local project
                for _, file in ipairs(package.Sources) do
                    if file:match("^[^/]+%.csproj$") then
                        if project then raise("Ambiguous C# fixture project") end
                        project = source .. file
                    end
                end
                if not project then raise("Missing C# fixture project") end
                local directory = sdk_link(ctx, source, "sdk/languages/csharp")
                l.contains(l.source(ctx, project), "<ManagedSdkDirectory>" .. directory .. "</ManagedSdkDirectory>", project)
            end
        end
    end
    return true
end
