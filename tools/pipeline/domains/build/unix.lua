-- Common native tool contract. The host descriptor supplies the triple and archive pins.
function archive_host(e,planted)
    assert(e.tar == "/usr/bin/tar" and e.curl == "/usr/bin/curl" and not e.envs.SystemRoot,
           "archive process inherited an outside program or system root")
end

function hidden_fixture(ctx,f,root,relative)
    local name = "lib/." .. path.filename(relative)
    f.put(root,name)
    return name
end

function configure(e, ctx, read)
    local bootstrap = path.join(ctx.root, ".data", ctx.host)
    local file = path.join(e.backend, "toolchain.json")
    local reviewed
    if ctx.slot then
        local slot = import("tools.pipeline.domains.build.slot_unix",{rootdir=ctx.root,anonymous=true})
        reviewed = slot.active(ctx)
        assert(e.files.file_hash(file) == reviewed.toolchainSha256,"changed selected toolchain descriptor")
    end
    local pins = read(file)
    e.pins, e.packages = pins, {}
    e.target_triple, e.version = pins.Target, pins.RustVersion
    e.data = reviewed and ctx.data_root or bootstrap
    e.output, e.cargo_home = path.join(e.data,"build"), path.join(e.data,"cache/cargo")
    e.explicit_target = true
    e.rust = path.join(e.data, "tools/rust")
    e.system_paths, e.git, e.tar, e.curl = {"/usr/bin","/bin"}, "/usr/bin/git", "/usr/bin/tar", "/usr/bin/curl"
    e.envs.LANG = "C"
    if ctx.lifecycle_tools then
        assert(not ctx.slot and ctx.slot_driver and ctx.slot_driver.isolated and
            ctx.slot_driver.task == "ws-slot" and ctx.lifecycle_tools.slot == ctx.inputs.slot,
            "unexpected Unix controller tools")
        local tools = ctx.lifecycle_tools
        assert(e.files.file_hash(tools.git.path) == tools.git.sha256 and
            e.files.file_hash(tools.tar.path) == tools.tar.sha256,"changed Unix bootstrap tools")
        e.git,e.tar = tools.git.path,tools.tar.path
    end
    if reviewed then
        assert(e.files.file_hash(file) == reviewed.toolchainSha256 and
            e.data == path.join(ctx.root,".data/tmp/validation-"..ctx.slot),"wrong selected toolchain root")
        e.slot_bootstrap = {root=bootstrap,program=reviewed.xmake.path,tools=reviewed}
        e.git,e.tar,e.curl = reviewed.git.path,reviewed.tar.path,nil
        e.linker,e.linker_hash = reviewed.linker.path,reviewed.linker.sha256
        e.envs.CC,e.envs.SDKROOT = e.linker,reviewed.sdkRoot
        e.envs.HOME = path.join(e.data,"tmp/home")
        e.envs.XDG_CACHE_HOME,e.envs.XDG_CONFIG_HOME = path.join(e.data,"cache/xdg"),path.join(e.data,"tmp/config")
        for _,dir in ipairs({e.envs.HOME,e.envs.XDG_CACHE_HOME,e.envs.XDG_CONFIG_HOME}) do e.files.directory(dir) end
        return
    end
    e.envs.HOME = os.getenv("HOME")
    if ctx.command ~= "setup" and ctx.command ~= "doctor" then
        local cc, digest = ctx.inputs.Linker, ctx.inputs.LinkerSha256
        assert(cc and path.is_absolute(cc) and os.isfile(cc) and digest and hash.sha256(cc):upper() == digest:upper(),
            "native builds require an absolute Linker and matching LinkerSha256")
        e.linker, e.envs.CC, e.linker_hash = cc, cc, digest:upper()
    end
end
