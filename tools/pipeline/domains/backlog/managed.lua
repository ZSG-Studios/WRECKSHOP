-- movement-csharp has a shared Mono reactor and a separate, ordered WRKD payload.
-- Work stays private to this attempt. Only the Rust packer writes the artifacts.
local domain = "tools/pipeline/domains/backlog"
local addon = "addons/csharp/movement/shared/src"
local catalog = "tools/pipeline/domains/build/catalog.json"
local bindings = "tools/addons/dotnet/bindings.proj"
local inputs = {
    addon, "sdk/languages/csharp", "sdk/runtimes/dotnet", catalog, bindings,
    "tools/addons/dotnet/pack/src", "tools/addons/dotnet/pack/Cargo.toml",
    "Cargo.toml", "Cargo.lock", ".cargo", "game/Cargo.toml", "game/runtime/addon-worker/Cargo.toml",
    "game/shared/world/Cargo.toml", domain .. "/common.lua",
    domain .. "/managed.lua", domain .. "/managed.cs", domain .. "/managed.csproj"
}

local function absent(file)
    assert(not os.exists(file) and not os.islink(file), "Preserving existing managed output " .. file)
end

-- SDK resolution searches the process and project ancestry independently.
local function check_sdk(dir)
    while dir and path.is_absolute(dir) do
        local config = path.join(dir, "global.json")
        assert(not os.exists(config) and not os.islink(config), "External SDK selection " .. config)
        local parent = path.directory(dir)
        if parent == dir then break end
        dir = parent
    end
end

local function projects(ctx)
    local src = path.join(ctx.root, addon)
    local entries = {}
    for _, file in ipairs(os.files(path.join(src, "*"), {hidden = true})) do
        if file:lower():match("%.csproj$") then table.insert(entries, file) end
    end
    assert(#entries == 1 and path.filename(entries[1]) == "Wreck.Addon.csproj",
           "Expected exactly one C# entry project in " .. src)
    for _, dir in ipairs({src, path.join(src, "Gameplay"), path.join(ctx.root, "sdk/languages/csharp"),
                         path.join(ctx.root, domain), path.directory(path.join(ctx.root, bindings))}) do
        check_sdk(dir)
    end
    return entries[1]
end

local function compile_project(run, work, project, label)
    local output = path.join(work, label)
    run("dotnet", {
        "build", project, "--configuration", "Release", "--artifacts-path", output .. "-artifacts",
        "--output", output, "--nologo", "--disable-build-servers", "-m:1",
        "-p:RestoreConfigFile=" .. path.join(work, "NuGet.Config"), "-p:NuGetAudit=false",
        "-p:UseSharedCompilation=false", "-p:DebugType=None", "-p:DebugSymbols=false",
        "-p:IncludeSourceRevisionInInformationalVersion=false"
    }, label)
    return output
end

local function prepare_headers(ctx, common, run, work, runtime)
    local generated = path.join(work, "bindings")
    os.mkdir(generated)
    -- The original task file locates MonoTargets beside the Wasm SDK. Resolve
    -- both recorded packages explicitly even on hosts with independent roots.
    local source = io.readfile(path.join(ctx.root, bindings), {encoding = "binary"})
    local lookup = "$(SdkPack)/../Microsoft.NET.Runtime.MonoTargets.Sdk/"
    local first, last = source:find(lookup, 1, true)
    assert(first and not source:find(lookup, last + 1, true), "Unexpected MonoTargets task location")
    local project = path.join(generated, "bindings.proj")
    io.writefile(project, source:sub(1, first - 1) .. "$(MonoTargets)/" .. source:sub(last + 1),
                 {encoding = "binary"})
    run("dotnet", {
        "msbuild", project, "-t:Generate", "-nologo", "-nr:false", "-m:1",
        "-p:SdkPack=" .. common.tool(ctx, "monosdk"), "-p:MonoTargets=" .. common.tool(ctx, "monotargets"),
        "-p:Runtime=" .. runtime, "-p:Out=" .. generated
    }, "bindings")
    -- Leave the SDK's complete import table outside the compiler include path.
    local helper = compile_project(run, work, path.join(ctx.root, domain, "managed.csproj"), "metadata")
    run("dotnet", {path.join(helper, "Wreck.Managed.Metadata.dll"), runtime, generated, work}, "headers")
    os.cp(path.join(generated, "wasm_m2n_invoke.g.h"), path.join(work, "wasm_m2n_invoke.g.h"))
end

local function link_reactor(ctx, run, work, native)
    local src = path.join(ctx.root, "sdk/runtimes/dotnet")
    os.cp(path.join(native, "System.Private.CoreLib.dll"), path.join(work, "System.Private.CoreLib.dll"))
    os.cp(path.join(src, "noncrypto.h"), path.join(work, "noncrypto.h"))
    local target = "--target=wasm32-wasip1"
    local flags = {
        target, "-Oz", "-msimd128", "-DINVARIANT_GLOBALIZATION", "-DINVARIANT_TIMEZONE",
        "-DWASM_LIBRARY_MODE", "-DTARGET_WASI", "-I.", "-ffile-prefix-map=" .. native .. "=mono",
        "-I" .. path.join(native, "include/wasm"), "-I" .. path.join(native, "include/mono-2.0"),
        "-I" .. path.join(native, "include")
    }
    local link = {target, "-mexec-model=reactor"}
    for _, unit in ipairs({"reactor.c", "network-deny.c", "driver.c", "runtime.c", "pinvoke.c",
                           "stubs.c", "synthetic-pthread.c"}) do
        local owner = (unit == "reactor.c" or unit == "network-deny.c") and src or path.join(native, "src")
        local extra = unit == "runtime.c" and {"-DGEN_PINVOKE"} or {}
        run("clang", table.join(flags, extra, {"-c", path.join(owner, unit), "-o", unit .. ".o"}), unit)
        table.insert(link, unit .. ".o")
    end
    run("clang", {target, "-c", path.join(src, "framework.s"), "-o", "framework.o"}, "framework")
    table.insert(link, "framework.o")
    for _, lib in ipairs({
        "monosgen-2.0", "mono-ee-interp", "mono-icall-table", "mono-wasm-simd",
        "mono-component-marshal-ilgen-static", "mono-component-debugger-stub-static",
        "mono-component-diagnostics_tracing-stub-static", "mono-component-hot_reload-stub-static",
        "System.Native", "System.Globalization.Native", "System.IO.Compression.Native", "z",
        "zstd", "System.Native.TimeZoneData.Invariant"
    }) do
        table.insert(link, path.join(native, "lib" .. lib .. ".a"))
    end
    run("clang++", table.join(link, {
        "-Wl,-z,stack-size=262144,--export=copy_passive,--gc-sections,--strip-all,--max-memory=67108864,--fatal-warnings",
        "-lwasi-emulated-process-clocks", "-lwasi-emulated-signal", "-lwasi-emulated-mman", "-lpthread",
        "-o", "linked.wasm"
    }), "link")
end

-- Keep the caller's task-bound SDK for every lookup, compiler and packer invocation.
function build(ctx, common, stage, outfile, reuse)
    common.host(ctx)
    stage = path.absolute(stage)
    local work = path.join(stage, "managed")
    outfile = path.absolute(outfile, stage)
    absent(work)
    absent(outfile)
    local before = common.snapshot(ctx, inputs)
    local project = projects(ctx)
    local assemblies = common.read_json(path.join(ctx.root, catalog)).Assemblies
    assert(#assemblies == 3 and assemblies[1] == "Wreck.Addon.dll" and assemblies[2] == "Wreck.Gameplay.dll"
           and assemblies[3] == "Wreck.Managed.Sdk.dll", "Unexpected movement-csharp assembly inventory")
    local runtime = path.join(common.tool(ctx, "monowasi"), "runtimes/wasi-wasm")
    local framework = path.join(runtime, "lib/net11.0")
    common.tool(ctx, "dotnet")
    common.tool(ctx, "wasi")
    os.mkdir(work)
    io.writefile(path.join(work, "NuGet.Config"),
                 "<configuration><packageSources><clear /></packageSources></configuration>\n")
    local prefix = "managed-" .. common.digest(work):sub(1, 16) .. "-"
    local function run(name, args, label)
        if name == "dotnet" and (args[1] == "build" or args[1] == "msbuild") then
            check_sdk(work)
            check_sdk(path.directory(args[2]))
            args = table.join(args, {
                "-noAutoResponse", "-p:ImportDirectoryBuildProps=false", "-p:ImportDirectoryBuildTargets=false",
                "-p:ImportDirectoryPackagesProps=false", "-p:MSBuildUserExtensionsPath=" .. path.join(work, "no-user-extensions")
            })
        end
        common.checked(ctx, name, args, prefix .. label, {cwd = work})
    end
    local function pack(args)
        local argv = table.join({"run", "--locked", "--offline", "--frozen",
            "--manifest-path", path.join(ctx.root, "Cargo.toml"), "--package", "wreckshop-dotnet-pack", "--"}, args)
        common.checked(ctx, "cargo", argv, prefix .. args[1], {cwd = ctx.root})
    end

    local image = path.join(work, "dotnet.wasm.pending")
    if reuse then
        reuse(image)
    else
        prepare_headers(ctx, common, run, work, runtime)
        link_reactor(ctx, run, work, path.join(runtime, "native"))
        pack({"image", path.join(work, "linked.wasm"), path.join(work, "framework.txt"), framework, image})
    end
    local image_hash = common.sha256(image)
    pack({"check-image", image, framework})
    local output = compile_project(run, work, project, "assemblies")
    local payload = path.join(work, "addon.wrkd.pending")
    pack(table.join({"bundle", payload, output, assemblies[1]}, assemblies))
    local payload_hash = common.sha256(payload)
    pack(table.join({"check-bundle", payload, output}, assemblies))

    assert(not ctx.cancelled() and before == common.snapshot(ctx, inputs), "Managed build cancelled or inputs changed")
    assert(common.sha256(image) == image_hash and common.sha256(payload) == payload_hash,
           "Managed packer output changed during checking")
    local module = path.join(work, "dotnet.wasm")
    absent(module)
    absent(outfile)
    os.mv(image, module)
    os.mv(payload, outfile)
    assert(common.sha256(module) == image_hash and common.sha256(outfile) == payload_hash,
           "Published managed bytes differ from checked outputs")
    return module
end
