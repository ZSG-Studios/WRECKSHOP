local here = os.scriptdir()
local host = import("slot_host", {rootdir=path.join(here,"../../core"), anonymous=true})

function slot_supported(arch, command)
    return host.supported(here, arch, command)
end

function slot_linker()
    return true
end

function hardlink(source, link)
    os.runv("/bin/ln", {source, link})
end

-- Match lifecycle-native Slot::registration before consuming a step.
function slot_owner(root)
    return path.normalize(root)
end
