function capture(ctx, common)
    local files = import("files", {rootdir = path.join(ctx.root, "tools/pipeline/domains/build"), anonymous = true})
    local paths = {"Cargo.toml", "Cargo.lock", ".cargo", "game/Cargo.toml", "game/runtime/addon-worker/Cargo.toml",
        "tools/addons/dotnet/pack/Cargo.toml", "game/shared/world", "xmake.lua",
        "tools/tests/expected.json", "tools/tests/register.json",
        "tools/pipeline/core", "tools/pipeline/backends/" .. ctx.host, "tools/pipeline/domains/backlog",
        "tools/pipeline/domains/build", "tools/tests/suites/native-world"}
    local result = files.snapshot(ctx.root, paths)
    result.engine = common.engine(ctx)
    table.insert(paths, "engine")
    return paths, result
end

function tools(ctx, common, backend)
    local platform = common.host(ctx)
    local env = common.build_env(ctx)
    local triple = assert(env.target_triple, "missing world target")
    local compiler = common.program(ctx, "rustc")
    local linker = assert(env.linker, "missing world linker")
    local linker_version = backend.linker(ctx, common, env)
    assert(compiler == env.rustc, "world compiler differs from Cargo")
    local compiler_version = common.checked(ctx, "rustc", {"--version"}, "world-compiler")
    assert(compiler_version:match("^rustc ") and linker_version:find("%S"), "world tool versions unavailable")
    return {triple = triple, suffix = platform.exe_suffix, compiler_path = compiler, linker_path = linker,
            compiler = compiler_version, linker = linker_version,
            compiler_hash = common.sha256(compiler), linker_hash = common.sha256(linker),
            artifacts = {}, harnesses = {}}
end

function confirm(ctx, common, record)
    local _, current = capture(ctx, common)
    for name, digest in pairs(record.inputs) do
        assert(current[name] == digest, "changed world input " .. name)
    end
    for name in pairs(current) do assert(record.inputs[name], "new world input " .. name) end
    local tools = record.build
    assert(common.sha256(tools.compiler_path) == tools.compiler_hash and
           common.sha256(tools.linker_path) == tools.linker_hash, "world tools changed")
    for image, digest in pairs(tools.harnesses) do
        assert(common.sha256(image) == digest, "changed world test executable " .. image)
    end
    for file, digest in pairs(tools.artifacts) do
        assert(common.sha256(path.join(ctx.work_dir, file)) == digest, "changed world evidence " .. file)
    end
end
