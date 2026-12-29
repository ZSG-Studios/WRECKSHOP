-- Resolve identities only. Capability, toolchain and admission checks belong to the caller.
local systems = {windows = "windows", linux = "linux", macos = "macos", macosx = "macos", darwin = "macos"}
local cpus = {x64 = "x86_64", amd64 = "x86_64", x86_64 = "x86_64", arm64 = "aarch64", aarch64 = "aarch64"}

local function normalize(names, value, label)
    local key = type(value) == "string" and names[value:lower()]
    if not key then raise("Unsupported %s: %s", label, tostring(value)) end
    return key
end

local function descriptor(root, system)
    local directory = path.join(root, "tools", "pipeline", "backends", system)
    if not os.isfile(path.join(directory, "platform.lua")) then
        raise("Missing platform descriptor for %s", system)
    end
    local spec = import("platform", {rootdir = directory, anonymous = true}).describe()
    if spec.name ~= system or not cpus[spec.arch] or type(spec.exe_suffix) ~= "string" then
        raise("Invalid platform descriptor for %s", system)
    end
    return spec
end

function resolve(root, host, target, host_arch, target_arch)
    if type(root) ~= "string" or not path.is_absolute(root) then raise("Expected absolute project root") end
    local current = systems[os.host():lower()]
    host = normalize(systems, host == nil and os.host() or host, "host")
    target = normalize(systems, target == nil and host or target, "target")
    local source = descriptor(root, host)
    local destination = target == host and source or descriptor(root, target)
    if host_arch == nil then host_arch = host == current and os.arch() or source.arch end
    if target_arch == nil then target_arch = destination.arch end
    host_arch = normalize(cpus, host_arch, "host architecture")
    target_arch = normalize(cpus, target_arch, "target architecture")
    if host_arch ~= source.arch then raise("Unsupported host %s/%s", host, host_arch) end
    if target_arch ~= destination.arch then raise("Unsupported target %s/%s", target, target_arch) end
    local same = host == target and host_arch == target_arch
    return {
        host = host, host_arch = host_arch, host_exe_suffix = source.exe_suffix,
        target = target, target_arch = target_arch, target_exe_suffix = destination.exe_suffix,
        arch = target_arch, exe_suffix = destination.exe_suffix,
        cross = not same, can_execute = same and host == current and cpus[os.arch():lower()] == host_arch
    }
end
