-- Exercise bootstrap admission and allocation without invoking setup or the network.
function check(ctx, row, work_dir)
    local options = {rootdir=ctx.root,anonymous=true}
    local installation = import("tools.pipeline.domains.build.installation",options)
    local files = import("tools.pipeline.domains.build.files",options)
    local protected = import("lib.lua.pcall",{anonymous=true})
    local request = {
        root=work_dir, command="setup", host="windows", target="windows",
        host_arch="x86_64", target_arch="x86_64", input_digest=files.digest("reviewed fixture"),
        inputs={ColdBootstrap=true,Fetch=true}
    }
    local function refuses(change)
        local copy = table.copy(request)
        for key,value in pairs(change) do copy[key] = value end
        local ok, failure = protected(function() installation.cold_root(copy,files) end)
        assert(not ok and tostring(failure):find("ColdBootstrap requires",1,true), "unexpected bootstrap verdict")
        assert(not os.exists(path.join(work_dir,".data")), "refused request created output")
    end
    refuses({offline=true})
    refuses({slot="empty",data_root=work_dir})
    refuses({command="doctor"})
    refuses({target_arch="arm64"})
    refuses({input_digest=false})
    refuses({inputs={ColdBootstrap=true}})
    local first = installation.cold_root(request,files)
    io.writefile(path.join(first,"retained.txt"),"original")
    local second = installation.cold_root(request,files)
    local parent = path.join(work_dir,".data/tmp/n0-bootstrap")
    assert(first ~= second and path.directory(first) == parent and path.directory(second) == parent)
    assert(#files.entries(second) == 0 and io.readfile(path.join(first,"retained.txt")) == "original")
    return true
end
