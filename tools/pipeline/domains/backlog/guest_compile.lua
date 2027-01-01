-- Immutable, per-run products. A passed fixture never reuses an unverified export.
function c_family_command(id, src, output)
    assert(id == "c" or id == "cpp", "Expected C or C++ movement guest")
    local cpp = id == "cpp"
    local command = cpp and "clang++" or "clang"
    local args = table.join(cpp and {"-std=c++23","-fno-exceptions","-fno-rtti"} or {"-std=c17"}, {
        "--target=wasm32-wasip1","-O3","-ffreestanding","-nostdlib",
        "-Wl,--no-entry,--strip-all,--export-memory,--export=wreck_buffer,--export=wreck_exchange",
        -- Keep the data-before-stack layout with LLVM's newer stack-first default.
        "-Wl,--no-stack-first,--global-base=1024,-z,stack-size=4096,--initial-memory=65536,--max-memory=65536",
        path.join(src,"bridge." .. id),"-o",output})
    return command,args
end

local function direct(ctx, common, id, src, output, stage)
    local command, args
    if id == "c" or id == "cpp" then
        command,args = c_family_command(id,src,output)
    elseif id == "rust" then
        command = "rustc"
        args = {"--target","wasm32-unknown-unknown","--crate-type","cdylib","--edition","2021",
                "-C","linker=" .. common.build_env(ctx).lld,
                "-C","opt-level=3","-C","panic=abort","-C","strip=symbols","-C","link-arg=--no-entry",
                "-C","link-arg=--export-memory","-C","link-arg=-z","-C","link-arg=stack-size=4096",
                "-C","link-arg=--initial-memory=65536","-C","link-arg=--max-memory=65536",
                path.join(src,"bridge.rs"),"-o",output}
    elseif id == "zig" then
        command = "zig"
        args = {"build-exe",path.join(src,"bridge.zig"),"-target","wasm32-freestanding","-O","ReleaseSmall",
                "-fno-entry","-fstrip","--export-memory","--global-base=4096","--export=wreck_buffer",
                "--export=wreck_exchange","--stack","4096","--initial-memory=65536","--max-memory=65536",
                "-femit-bin=" .. output}
    elseif id == "odin" then
        command = "odin"
        args = {"build",src,"-target:freestanding_wasm32","-no-entry-point","-no-crt",
                "-default-to-nil-allocator","-o:size",
                "-extra-linker-flags:--initial-memory=65536 --max-memory=65536 -z stack-size=4096","-out:" .. output}
    elseif id == "c3" then
        command = "c3c"
        args = {"compile",path.join(src,"addon.c3"),"--target","wasm32","--use-stdlib=no","--link-libc=no",
                "--no-entry","--linker=builtin","-O2","-z","--export-memory","-z","--export=wreck_buffer",
                "-z","--export=wreck_exchange","-z","--strip-all","-z","--initial-memory=65536",
                "-z","--max-memory=65536","-z","-zstack-size=4096","-o",output}
    elseif id == "assemblyscript" then
        command = "node"
        common.tool(ctx,"binaryen")
        common.tool(ctx,"long")
        args = {path.join(common.tool(ctx,"asc"),"bin/asc.js"),path.join(src,"addon.ts"),"--outFile",output,
                "--runtime","stub","--optimize","--noAssert","--maximumMemory","1"}
    else
        raise("No direct SDK for %s",id)
    end
    common.checked(ctx,command,args,"guest-" .. id,{cwd=stage})
    return output
end

-- Build may have a current runtime even when just the package payload
-- changed. Native verification still builds in an empty per-run directory.
local function reusable(ctx,common,target)
    if ctx.name ~= "build-addons" or ctx.inputs.rebuild or ctx.inputs.Rebuild or target.Profile == "direct" then
        return nil
    end
    local env = common.build_env(ctx)
    local base = path.join(ctx.root,"tools/pipeline/domains/build")
    local stamp = path.join(env.data,"build/addons",target.Id,"movement/portable.json")
    local module = path.join(env.data,"exports/addons/runtimes",target.Profile .. ".wasm")
    if not os.isfile(stamp) or not os.isfile(module) then return nil end
    local records = import("guest_tools",{rootdir=base,anonymous=true})
    local freshness = import("freshness",{rootdir=base,anonymous=true})
    local function key()
        local pins = records.records(ctx,common,target.Id)
        return freshness.runtime(ctx,ctx.root,target.Profile,pins)
    end
    local digest = common.sha256(stamp)
    local saved = common.read_json(stamp)
    if saved.runtime ~= key() or saved.module ~= common.sha256(module) then return nil end
    local function confirm(destination)
        assert(common.sha256(destination) == saved.module and common.sha256(module) == saved.module and
               common.sha256(stamp) == digest and key() == saved.runtime,"Runtime changed during staging")
    end
    local function stage(destination)
        assert(not os.exists(destination) and not os.islink(destination),"Reused runtime destination")
        os.cp(module,destination)
        confirm(destination)
    end
    return stage,function(destination,payload)
        confirm(destination)
        common.write_json(path.join(ctx.work_dir,"runtime-reuse.json"),{
            profile=target.Profile,module=saved.module,runtime=saved.runtime,stamp_sha256=digest,
            payload=common.sha256(payload),source=target.Id
        })
    end
end

local function reactor(ctx, common, stage, runtime)
    local base = common.tool(ctx,"luau")
    local sources = table.join(os.files(path.join(base,"Common/src/*.cpp")),os.files(path.join(base,"VM/src/*.cpp")))
    table.sort(sources)
    assert(#sources > 0,"Missing interpreter sources")
    local flags = {"--target=wasm32-wasip1","-mexec-model=reactor","-O3","-DNDEBUG","-fno-math-errno",
        "-mexception-handling","-mllvm","-wasm-enable-sjlj","-mllvm","-wasm-use-legacy-eh=false",
        "-Wl,--gc-sections,--strip-all,--export-memory,--stack-first,--max-memory=4194304",
        "-Wl,--wrap=__futexwait",
        "-Wl,--export=wreck_buffer,--export=wreck_load,--export=wreck_exchange",
        "-std=c++23","-fno-exceptions","-DLUA_USE_LONGJMP=1","-D_WASI_EMULATED_PROCESS_CLOCKS",
        "-I" .. path.join(base,"VM/include"),"-I" .. path.join(base,"Common/include"),"-Wl,-z,stack-size=65536",
        path.join(ctx.root,"sdk/runtimes/luau/adapter.cpp")}
    common.checked(ctx,"clang++",table.join(flags,sources,{"-lsetjmp","-lwasi-emulated-process-clocks","-o",runtime}),
                   "guest-luau-reactor",{cwd=stage})
end

local function luau(ctx, common, src, output, stage, reuse)
    local runtime = path.join(stage,"luau.wasm")
    if reuse then reuse(runtime) else reactor(ctx,common,stage,runtime) end
    local payload = common.checked(ctx,"luau-compile",{"--binary","-O2","-g0",path.join(src,"addon.luau")},
                                   "guest-luau-bytecode",{cwd=stage})
    assert(#payload > 0 and #payload <= 16384,"Luau payload outside the 16 KiB buffer")
    io.writefile(output,payload,{encoding="binary"})
    return runtime
end

function compile(ctx, common, target, stage)
    local slot = os.getenv("WRECKSHOP_VALIDATION_SLOT")
    if slot or ctx.slot or ctx.data_root then
        common.host(ctx)
        local env = common.build_env(ctx)
        assert(slot and slot == ctx.slot and slot == env.slot and env == ctx.backlog_env and
               env.data == ctx.data_root and ctx.offline == true and not ctx.cancelled() and
               stage == ctx.work_dir and path.is_absolute(stage) and os.isdir(stage) and not os.islink(stage),
               "Guest stage differs from the bound validation task")
        local payload = {csharp="addon.wrkd",luau="addon.luac"}
        assert(target.File == payload[target.Id],"Unexpected validation guest output")
    end
    local src = path.join(ctx.root,"addons",target.Id,"movement/shared/src")
    local output = path.join(stage,target.File or "addon.wasm")
    assert(not os.exists(output) and not os.islink(output),"Refusing to reuse guest output")
    local module
    local reuse,confirm = reusable(ctx,common,target)
    if target.Profile == "direct" then
        module = direct(ctx,common,target.Id,src,output,stage)
    elseif target.Profile == "luau" and target.Id == "luau" then
        module = luau(ctx,common,src,output,stage,reuse)
    elseif target.Profile == "dotnet" and target.Id == "csharp" then
        local managed = import("managed",{rootdir=path.join(ctx.root,"tools/pipeline/domains/backlog"),anonymous=true})
        module = managed.build(ctx,common,stage,output,reuse)
    else raise("Unsupported guest profile %s",target.Profile) end
    assert(os.filesize(module) > 0 and os.filesize(output) > 0,"Empty worker input")
    if confirm then confirm(module,output) end
    return module,output
end
