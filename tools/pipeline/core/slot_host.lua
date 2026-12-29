-- Backends call this lazily. Build owns its exact command matrix. Never
-- consult the lifecycle bridge, which asks Verification for this answer.
function supported(folder, arch, command)
    local file = path.join(folder,"build.lua")
    if not os.isfile(file) or os.islink(file) then return false, "Missing isolated Build backend" end
    local build = import("build", {rootdir=folder, anonymous=true})
    if type(build.slot_supported) ~= "function" then return false, "Missing isolated Build capability" end
    local allowed, reason = build.slot_supported(arch, command)
    if allowed ~= true then return false, reason or "Unsupported isolated Build operation" end
    return true
end

-- The selected toolchain is independent of the primary installation.
-- Only a completed native step can seal the case-owned result.
function installation(ctx, request, step, result, tools, marker)
    local data = import("data", {rootdir=os.scriptdir(), anonymous=true})
    local dir = ctx.data_root
    for _, name in ipairs({"validation","toolchain",ctx.command,step}) do
        dir = path.join(dir,name)
        assert(os.isdir(dir) and not os.islink(dir), "Missing or linked selected toolchain receipt directory")
    end
    local file = path.join(dir,"result.json")
    assert(os.isfile(file) and not os.islink(file) and marker.installSha == hash.sha256(file):upper(),
           "Missing or unsealed selected toolchain receipt")
    local row = data.read(file)
    assert(data.is_object(result) and type(result.fingerprint) == "string" and #result.fingerprint == 64 and
           result.fingerprint:match("^[A-F0-9]+$") and data.is_object(row) and row.fingerprint == result.fingerprint and
           row.schema == 1 and row.command == ctx.command and row.result == "pass" and row.exitCode == 0 and
           row.slot == ctx.slot and row.job == ctx.job and row.phase == ctx.phase and row.step == step and
           row.host == ctx.host and row.arch == ctx.host_arch and row.log == request.log and
           row.scopeSha == request.scopeSha and row.toolchainSha256 == tools.toolchainSha256 and
           row.ownerRootSha256 == tools.ownerRootSha256 and marker.installSha == hash.sha256(file):upper() and
           not ctx.cancelled(), "Missing or mismatched sealed toolchain result")
end
