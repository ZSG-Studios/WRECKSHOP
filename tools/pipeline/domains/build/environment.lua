function resolve(ctx)
    local platform = import("tools.pipeline.core.platform", {rootdir=ctx.root})
    local p = platform.resolve(ctx.root,ctx.host,ctx.target,ctx.host_arch,ctx.target_arch)
    assert(p.can_execute, "no qualified cross compiler for requested host and target")
    local slot = os.getenv("WRECKSHOP_VALIDATION_SLOT")
    if slot or ctx.slot or ctx.data_root then
        assert(slot and slot == ctx.slot and slot:match("^[a-z][a-z0-9%-]*$") and #slot <= 24 and
            ctx.slot_driver and ctx.slot_driver.isolated == true and ctx.slot_driver.task == "ws-slot" and
            ctx.data_root == path.join(ctx.root,".data/tmp/validation-"..slot) and os.getenv("WRECKSHOP_VALIDATION_DATA") == ctx.data_root
            and ctx.job and ctx.job == os.getenv("WRECKSHOP_VALIDATION_JOB") and ctx.cancelled and not ctx.cancelled(),
            "use the registered validation-lifecycle coordinator for slots")
    end
    assert(not ctx.root:find("$(", 1, true), "unsupported checkout substitution")
    ctx.inputs = ctx.inputs or {}
    ctx.host, ctx.target = p.host, p.target
    local e = {root=ctx.root, envs={}, paths={}, host=p.host, target=p.target, host_arch=p.host_arch,
        target_arch=p.target_arch, exe_suffix=p.exe_suffix, backend=path.join(ctx.root,"tools/pipeline/backends",p.host)}
    e.native_process_wait = p.host == "windows" and not slot and ctx.launch_record ~= nil
    e.binding = import("build", {rootdir=e.backend, anonymous=true})
    e.files = import("tools.pipeline.domains.build.files", {rootdir=ctx.root})
    e.invoke = import("tools.pipeline.domains.build.process", {rootdir=ctx.root, anonymous=true}).run
    local data = import("tools.pipeline.core.data", {rootdir=ctx.root})
    e.binding.configure(e, ctx, data.read)
    if ctx.bootstrap_root then
        assert(not slot and e.data == ctx.bootstrap_root, "invalid cold bootstrap data binding")
        e.envs.XMAKE_GLOBALDIR = path.join(e.data,"cache/xmake")
        e.envs.XMAKE_CONFIGDIR = path.join(e.data,"build/xmake")
    end
    if slot then
        assert(e.data == ctx.data_root,"no isolated data binding for this platform")
        e.slot, e.command = slot, ctx.command
        e.slot_driver = ctx.slot_driver
        e.envs.WRECKSHOP_VALIDATION_SLOT,e.envs.WRECKSHOP_VALIDATION_JOB,e.envs.WRECKSHOP_VALIDATION_DATA = slot,ctx.job,e.data
        local step = os.getenv("WRECKSHOP_VALIDATION_STEP")
        assert(step and #step == 64 and step:match("^[A-F0-9]+$"),"missing validation step digest")
        e.envs.WRECKSHOP_VALIDATION_STEP = step
        e.envs.XMAKE_GLOBALDIR,e.envs.XMAKE_CONFIGDIR = path.join(e.data,"cache/xmake"),path.join(e.data,"build/xmake")
    end
    for name,pin in pairs(e.packages) do e.paths[name] = path.join(e.data,"tools",pin.Directory) end
    local bin = path.join(e.rust,"bin")
    local lib = path.join(e.rust,"lib/rustlib",e.target_triple,"bin")
    e.rustc, e.cargo, e.lld = path.join(bin,"rustc"..p.exe_suffix), path.join(bin,"cargo"..p.exe_suffix), path.join(lib,"rust-lld"..p.exe_suffix)
    e.downloads = path.join(e.data,"cache/downloads")
    for _,d in ipairs({e.data,e.cargo_home,e.output,e.downloads,path.join(e.data,"tmp")}) do e.files.directory(d) end
    e.temp = e.files.unique(path.join(e.data,"tmp"))
    local vars = e.envs
    vars.CARGO_HOME, vars.CARGO_TARGET_DIR, vars.CARGO_NET_OFFLINE = e.cargo_home,e.output,"true"
    vars.RUSTC, vars.RUSTDOC = e.rustc, path.join(bin,"rustdoc"..p.exe_suffix)
    vars.TEMP, vars.TMP, vars.TMPDIR = e.temp,e.temp,e.temp
    vars.GIT_CEILING_DIRECTORIES = path.join(ctx.root,"engine")
    vars.GIT_TERMINAL_PROMPT, vars.GIT_CONFIG_NOSYSTEM, vars.GIT_CONFIG_GLOBAL = "0","1",path.join(e.temp,"no-gitconfig")
    vars.CARGO_BUILD_JOBS = os.getenv("CARGO_BUILD_JOBS")
    for _,name in ipairs({"RUST_BACKTRACE","RUST_LOG","HTTP_PROXY","HTTPS_PROXY","ALL_PROXY","NO_PROXY"}) do
        vars[name] = os.getenv(name)
    end
    if e.linker then vars["CARGO_TARGET_" .. e.target_triple:upper():gsub("%-","_") .. "_LINKER"] = e.linker end
    vars.ODIN_ROOT, vars.DOTNET_ROOT = e.paths.odin,e.paths.dotnet
    if e.paths.zig then vars.ZIG_LIB_DIR = path.join(e.paths.zig,"lib") end
    vars.ZIG_GLOBAL_CACHE_DIR, vars.ZIG_LOCAL_CACHE_DIR = path.join(e.data,"cache/zig/global"), path.join(e.temp,"zig")
    vars.DOTNET_CLI_HOME, vars.DOTNET_CLI_TELEMETRY_OPTOUT = path.join(e.data,"cache/dotnet"),"1"
    vars.DOTNET_GENERATE_ASPNET_CERTIFICATE,vars.DOTNET_SKIP_FIRST_TIME_EXPERIENCE = "false","1"
    vars.DOTNET_CLI_WORKLOAD_UPDATE_NOTIFY_DISABLE, vars.DOTNET_ADD_GLOBAL_TOOLS_TO_PATH = "1","false"
    vars.DOTNET_CLI_USE_MSBUILD_SERVER,vars.DOTNET_NOLOGO,vars.MSBuildEnableWorkloadResolver = "0","1","false"
    vars.NUGET_PACKAGES,vars.NUGET_HTTP_CACHE_PATH = path.join(e.data,"cache/nuget/packages"),path.join(e.data,"cache/nuget/http")
    vars.NUGET_PLUGINS_CACHE_PATH,vars.NUGET_SCRATCH = path.join(e.data,"cache/nuget/plugins"),e.temp
    local dirs = {bin,lib}
    if not e.slot_bootstrap and not ctx.lifecycle_tools then table.insert(dirs,1,path.directory(e.git)) end
    if e.bin then table.insert(dirs,e.bin) end
    if e.paths.zig then table.insert(dirs,e.paths.zig) end
    if e.paths.node then table.insert(dirs,e.paths.node) end
    for _,dir in ipairs(e.system_paths) do table.insert(dirs,dir) end
    vars.PATH = table.concat(dirs,path.envsep())
    local role = ({["play-client"]="client",["play-server"]="server"})[ctx.command]
    if role then
        local private = import("tools.pipeline.domains.build.private_files",{rootdir=ctx.root,anonymous=true})
        local image = path.join(e.output,"live",role,"wreckshop"..e.exe_suffix)
        local helper = private.role(ctx,e,image)
        vars.WRECKSHOP_PRIVATE_HELPER_SHA256 = helper.sha256
        if ctx.launch_record then
            ctx.launch_record.privateHelper = {sha256=helper.sha256,receiptSha256=helper.receiptSha256}
        end
    end
    return e
end
