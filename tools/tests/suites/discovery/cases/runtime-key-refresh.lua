function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local abi = import("domains.verification.discovery.abi", {rootdir = base, anonymous = true})
    local dir = f.checkout(ctx, work_dir, {"sdk/runtimes", "sdk/abi/abi.h", "tools/pipeline/domains/build",
                                         "tools/pipeline/core", "Cargo.toml", "Cargo.lock", ".cargo", "tools/addons/dotnet"})
    local header = path.join(dir, "sdk/abi/abi.h")
    local original = io.readfile(header, {encoding = "binary"})
    local luau, managed = evidence.runtime(dir, "luau"), evidence.runtime(dir, "dotnet")
    f.write(header, original .. "// changed")
    assert(evidence.runtime(dir, "luau") ~= luau, "changed header left Luau key current")
    assert(evidence.runtime(dir, "dotnet") == managed, "managed key includes unrelated header")
    f.write(header, original)
    assert(evidence.runtime(dir, "luau") == luau and evidence.runtime(dir, "dotnet") == managed)
    return true
end
