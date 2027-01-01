-- core.slot validates the selected command and its providers.
local build = import("domains.build.process", {rootdir = path.join(os.scriptdir(), "../.."), anonymous = true})

function slot_supported(arch)
    if arch ~= "x86_64" then return false, "Requires the Windows x64 slot driver" end
    return true
end

function slot_linker()
    return false
end

function hardlink(source, link)
    local system = assert(os.getenv("SystemRoot"), "missing Windows system directory")
    build.native_call(function()
        os.runv(path.join(system, "System32/fsutil.exe"), {"hardlink", "create", link, source})
        return true
    end)
end

-- Match lifecycle-native Slot::registration before consuming a step.
function slot_owner(root)
    return path.normalize(root):upper()
end
