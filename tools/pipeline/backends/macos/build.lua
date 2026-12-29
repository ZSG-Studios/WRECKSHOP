local domain = path.join(os.scriptdir(),"../../domains/build")

function slot_supported(arch,command)
    return import("slot_unix",{rootdir=domain,anonymous=true}).supported("macos",arch,command)
end

function slot_review(ctx,request)
    return import("slot_unix",{rootdir=domain,anonymous=true}).review(ctx,request)
end

function archive_host(e,planted)
    return import("tools.pipeline.domains.build.unix",{rootdir=e.root,anonymous=true}).archive_host(e,planted)
end

function hidden_fixture(ctx,f,root,relative)
    return import("tools.pipeline.domains.build.unix",{rootdir=ctx.root,anonymous=true}).hidden_fixture(ctx,f,root,relative)
end

function platform_input(key, value)
    if type(value) ~= "string" then return false end
    if key == "LinkerSha256" then return #value == 64 and value:match("^%x+$") ~= nil end
    return (key == "Linker" or key == "SDKROOT") and path.is_absolute(value)
end

function npm_path(node)
    return path.join(node,"lib/node_modules/npm/bin/npm-cli.js")
end

function pin_file(e, name)
    local file = path.join(e.backend,name .. ".json")
    return os.isfile(file) and file or path.join(e.backend,"toolchain.json")
end

-- The committed notices and template fixtures describe the Windows release.
-- Read only its reference data, independent of this host's toolchain.
function reference_pins(root)
    return path.join(root,"tools/pipeline/backends/windows")
end

function configure(e, ctx, read)
    import("tools.pipeline.domains.build.unix", {rootdir=ctx.root}).configure(e, ctx, read)
    if not ctx.slot and ctx.inputs.SDKROOT then
        assert(path.is_absolute(ctx.inputs.SDKROOT) and os.isdir(ctx.inputs.SDKROOT), "invalid Apple SDK path")
        e.envs.SDKROOT = ctx.inputs.SDKROOT
    end
end
