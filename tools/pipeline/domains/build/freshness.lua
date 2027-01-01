local function tools(ctx)
    return import("tools.pipeline.domains.build.files",{rootdir=ctx.root,anonymous=true})
end

function diff(e,root)
    local function git(...)
        return e.invoke(e,e.git,{"--no-optional-locks","-C",root,...})
    end
    local tree = git("diff","HEAD","--binary","--no-ext-diff","--no-textconv","--")
    local index = git("diff","--cached","--raw","--no-abbrev","--no-renames","--no-ext-diff","HEAD","--")
    local names = git("ls-files","-z","--others","--exclude-standard")
    local parts = {tree,index}
    for name in names:gmatch("[^%z]+") do
        table.insert(parts,name .. "\0" .. e.files.file_hash(path.join(root,name)))
    end
    return e.files.digest(table.concat(parts,"\0"))
end

function runtime_inputs(host,profile)
    local inputs = {"sdk/runtimes/" .. profile,"tools/pipeline/domains/backlog/guest_compile.lua",
        "tools/pipeline/domains/backlog/common.lua","tools/pipeline/domains/build/guests.lua",
        "tools/pipeline/core/build.lua","tools/pipeline/domains/build/environment.lua",
        "tools/pipeline/domains/build/slot_sdk.lua","tools/pipeline/domains/build/guest_tools.lua",
        "tools/pipeline/domains/build/process.lua","tools/pipeline/domains/build/freshness.lua",
        "tools/pipeline/backends/" .. host .. "/build.lua"}
    if profile == "dotnet" then
        table.join2(inputs,{"Cargo.toml","Cargo.lock",".cargo","game/Cargo.toml","game/runtime/addon-worker/Cargo.toml",
            "game/shared/world/Cargo.toml","tools/addons/dotnet/pack","tools/addons/dotnet/bindings.proj",
            "tools/pipeline/domains/backlog/managed.lua","tools/pipeline/domains/backlog/managed.cs",
            "tools/pipeline/domains/backlog/managed.csproj","tools/pipeline/domains/build/cargo.lua"})
    else
        assert(profile == "luau","unknown runtime")
        table.insert(inputs,"sdk/abi/abi.h")
    end
    return inputs
end

function runtime(ctx,root,profile,markers)
    local files = tools(ctx)
    local sources = files.snapshot(root,runtime_inputs(ctx.host,profile))
    for name,value in pairs(markers) do sources["tool/" .. name] = value end
    return files.fingerprint(sources)
end

function guest_inputs(ctx,item)
    local list = {item.Path,"Cargo.toml","Cargo.lock",".cargo","sdk/abi","game/runtime/bindings","game/runtime/addon-worker",
                  "tools/pipeline/domains/build","tools/pipeline/core","tools/pipeline/backends/"..ctx.host,
                  "tools/pipeline/domains/backlog","tools/tests/suites/native-abi","tools/tests/suites/native-guests",
                  "tools/pipeline/domains/verification/discovery/inventory.lua","sdk/languages/README.md"}
    if item.Language == "csharp" then table.insert(list,"sdk/languages/csharp") end
    if item.Language == "csharp" or item.Language == "luau" then
        table.join2(list,runtime_inputs(ctx.host,item.Language == "luau" and "luau" or "dotnet"))
    end
    return list
end

function state(ctx,root,receipt,inventory)
    local evidence = import("tools.pipeline.domains.verification.discovery.evidence",{rootdir=ctx.root,anonymous=true})
    if evidence.record(inventory,receipt.addon) ~= receipt.inputRecordSha256 then return "stale: tools/tests/expected.json record" end
    return evidence.changed(root,receipt.inputs,receipt.inputPaths)
end
