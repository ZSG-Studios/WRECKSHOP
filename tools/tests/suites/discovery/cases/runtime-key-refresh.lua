function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local keys = import("domains.build.freshness", {rootdir = base, anonymous = true})
    local files = import("domains.build.files", {rootdir = base, anonymous = true})
    local inputs,seen = {},{}
    for _,profile in ipairs({"luau","dotnet"}) do
        for _,input in ipairs(keys.runtime_inputs(ctx.host,profile)) do
            if not seen[input] then table.insert(inputs,input); seen[input] = true end
        end
    end
    local dir = f.checkout(ctx,work_dir,inputs)
    local function markers(names)
        local result = {}
        for _,name in ipairs(names) do result[name] = files.digest("fixture/" .. name) end
        return result
    end
    local vm = markers({"wasi","luau","luauc"})
    local net = markers({"rust","dotnet","monowasi","monosdk","monotargets","wasi"})
    local function runtime() return keys.runtime(ctx,dir,"luau",vm) end
    local function managed() return keys.runtime(ctx,dir,"dotnet",net) end
    local header = path.join(dir, "sdk/abi/abi.h")
    local original = io.readfile(header, {encoding = "binary"})
    local luau, dotnet = runtime(), managed()
    f.write(header, original .. "// changed")
    assert(runtime() ~= luau, "changed header left Luau key current")
    assert(managed() == dotnet, "managed key includes unrelated header")
    f.write(header, original)
    assert(runtime() == luau and managed() == dotnet)
    local compiler = net.rust
    net.rust = files.digest("fixture/changed-rust")
    assert(managed() ~= dotnet and runtime() == luau, "compiler marker not scoped to the managed runtime")
    net.rust = compiler
    assert(managed() == dotnet, "restored tool marker did not restore the key")
    return true
end
