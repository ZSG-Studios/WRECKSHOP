-- Xmake queries the native machine hive directly, before setup has a compiler.
local function system_directories()
    local key = [[HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows NT\CurrentVersion;SystemRoot]]
    local root = winos.registry_query(key)
    assert(type(root) == "string" and root:match("^%a:[/\\]") and path.is_absolute(root),
           "invalid registered Windows root")
    root = path.normalize(root)
    local sys = path.join(root, "System32")
    assert(os.isdir(root) and not os.islink(root) and os.isdir(sys) and not os.islink(sys),
           "missing or linked Windows directory")
    return root, sys
end

function platform_input(key, value)
    return type(value) == "string" and key == "Git" and path.is_absolute(value)
end

function npm_path(node)
    return path.join(node,"node_modules/npm/bin/npm-cli.js")
end

function pin_file(e, name)
    return path.join(e.backend,name .. ".json")
end

function reference_pins(root)
    return path.join(root,"tools/pipeline/backends/windows")
end

function relocate_notice_linker(e)
    e.linker = e.lld
    e.envs["CARGO_TARGET_" .. e.target_triple:upper():gsub("%-","_") .. "_LINKER"] = e.linker
end

-- A selected task inherits the owner's recorded Git path. Searching its
-- relocated environment would let a tool directory select a different Git.
local function selected_git(ctx,e,read)
    local ledger = path.join(ctx.root,".data/tmp/validation-lifecycle")
    local running = read(path.join(ledger,ctx.slot..".running.json"))
    local nonce = running.log:match("^"..ctx.slot:gsub("%-","%%-").."%-step%-([0-9a-f]+)%.log$")
    assert(nonce and #nonce == 32 and running.slot == ctx.slot and running.job == ctx.job,"wrong selected Git owner")
    local file = path.join(ledger,running.log..".request.json")
    local step = os.getenv("WRECKSHOP_VALIDATION_STEP")
    assert(step and e.files.file_hash(file) == step,"unbound selected Git request")
    local request = read(file)
    assert(request.slot == ctx.slot and request.job == ctx.job and request.log == running.log and
        request.task == "ws-slot" and request.action == "consume" and request.offline == true and
        path.normalize(request.data) == path.normalize(ctx.data_root) and e.files.file_hash(file) == step and
        (not ctx.inputs.Git or ctx.inputs.Git == request.git) and not ctx.cancelled(),"changed selected Git request")
    assert(type(request.git) == "string" and path.is_absolute(request.git) and
        e.files.file_hash(request.git) == request.gitSha,"missing or changed selected Git")
    return request.git
end

function configure(e, ctx, read)
    local pins = read(path.join(e.backend, "rust.json"))
    e.pins, e.packages = pins, read(path.join(e.backend, "packages.json"))
    e.data = ctx.bootstrap_root or ctx.data_root or path.join(e.root, ".data")
    e.target_triple, e.version = pins.Target, pins.Version
    e.rust = path.join(e.data, "tools/rust", pins.Version .. "-" .. pins.Target)
    e.bin = path.join(e.data, "tools/bin")
    e.shim = path.join(e.root, "tools/windows/zig.rs")
    e.cargo_home, e.output = path.join(e.data, "cache/cargo"), path.join(e.data, "build")
    local system, sys = system_directories()
    e.system_directory = sys
    e.envs.SystemRoot, e.envs.windir, e.envs.SystemDrive = system, system, system:sub(1, 2)
    e.tar, e.curl, e.certutil = path.join(sys, "tar.exe"), path.join(sys, "curl.exe"), path.join(sys, "certutil.exe")
    e.system_paths = {sys, system}
    e.envs.ComSpec = path.join(sys, "cmd.exe")
    for _, key in ipairs({"PATHEXT","OS","NUMBER_OF_PROCESSORS",
        "PROCESSOR_ARCHITECTURE","PROCESSOR_IDENTIFIER","COMPUTERNAME","USERNAME","USERDOMAIN","USERPROFILE",
        "HOMEDRIVE","HOMEPATH","APPDATA","LOCALAPPDATA","PUBLIC","ProgramData","ALLUSERSPROFILE",
        "ProgramFiles","ProgramFiles(x86)","ProgramW6432","CommonProgramFiles","CommonProgramFiles(x86)"}) do
        e.envs[key] = os.getenv(key)
    end
    local git = ctx.inputs.Git
    if ctx.slot then
        git = selected_git(ctx,e,read)
    elseif not git then
        for _, p in ipairs(path.splitenv(os.getenv("PATH") or "")) do
            if path.is_absolute(p) and os.isfile(path.join(p, "git.exe")) then git = path.join(p, "git.exe"); break end
        end
    end
    assert(git and path.is_absolute(git) and os.isfile(git) and path.filename(git):lower() == "git.exe", "Git for Windows required")
    e.git = git
    local pinned = {cargo=true,rustc=true,rustdoc=true,["rust-lld"]=true,zig=true,["zig-cc"]=true,
        ["zig-cxx"]=true,["zig-ar"]=true,node=true,xmake=true,clang=true,dotnet=true}
    for _,file in ipairs(os.files(path.join(path.directory(git),"*"),{hidden=true})) do
        assert(not pinned[path.basename(file):lower()], "Git directory shadows a pinned program " .. path.filename(file))
    end
    e.linker = path.join(e.rust, "lib/rustlib", pins.Target, "bin/rust-lld.exe")
    local vars = e.envs
    vars.CC_x86_64_pc_windows_gnullvm = path.join(e.bin, "zig-cc.exe")
    vars.CXX_x86_64_pc_windows_gnullvm = path.join(e.bin, "zig-cxx.exe")
    vars.AR_x86_64_pc_windows_gnullvm = path.join(e.bin, "zig-ar.exe")
    vars.CFLAGS_x86_64_pc_windows_gnullvm = "-fsanitize-trap=undefined"
    vars.CXXFLAGS_x86_64_pc_windows_gnullvm = "-fsanitize-trap=undefined"
end

function complete_rust(e, destination, invoke)
    local definitions = path.join(e.paths.zig, "lib/libc/mingw")
    local zig = path.join(e.paths.zig, "zig.exe")
    for _, name in ipairs(e.pins.ImportLibraries) do
        local lib = path.join(destination, "lib/rustlib", e.target_triple, "lib/self-contained/lib" .. name .. ".a")
        assert(not os.exists(lib), "unexpected duplicate import library " .. name)
        local source = path.join(definitions, "lib-common", name .. ".def")
        if not os.isfile(source) then
            local temp = path.join(e.temp, hash.uuid4() .. ".def")
            invoke(e, zig, {"cc","--target=x86_64-windows-gnu","-E","-P","-w","-x","c",
                "-I",path.join(definitions,"def-include"),source .. ".in","-o",temp})
            source = temp
        end
        invoke(e, zig, {"dlltool","-m","i386:x86-64","-d",source,"-l",lib})
        assert(os.isfile(lib), "missing import library " .. name)
    end
end

function shims(e, stage, invoke)
    local output = path.join(stage, "zig-cc.exe")
    invoke(e, e.rustc, {"--edition","2024","-C","linker=" .. e.linker,"-C","link-self-contained=yes",e.shim,"-o",output})
    for _, tool in ipairs({"zig-cxx.exe","zig-ar.exe"}) do os.cp(output, path.join(stage, tool)) end
end

function sha512(e, file, invoke)
    local output = invoke(e, e.certutil, {"-hashfile",file,"SHA512"})
    for line in output:gmatch("[^\r\n]+") do
        local hex = line:gsub("%s", "")
        if #hex == 128 and hex:match("^%x+$") then return hex:upper() end
    end
    raise("no SHA512 digest for %s", file)
end

function archive_host(e,planted)
    assert(e.system_directory and path.directory(e.tar) == e.system_directory and path.directory(e.curl) == e.system_directory)
    assert(e.envs.SystemRoot == path.directory(e.system_directory) and e.envs.SystemRoot ~= planted,
           "archive process inherited a planted system root")
end

function hidden_fixture(ctx,f,root,relative)
    local file = f.put(root,relative)
    local e = import("tools.pipeline.core.build",{rootdir=ctx.root,anonymous=true}).env(ctx)
    local program = path.join(e.system_directory, "attrib.exe")
    e.invoke(e,program,{"+H","+S",file})
    local attributes = e.invoke(e,program,{file}):sub(1,20)
    assert(attributes:find("H",1,true) and attributes:find("S",1,true),"missing hidden and system attributes")
    return relative
end

local function prepare_signature_check(e)
    assert(e.host == "windows" and e.target == e.host and e.host_arch == "x86_64" and e.target_arch == e.host_arch,
           "OS binary verification requires a Windows x64 host")
    local install = import("tools.pipeline.domains.build.installation", {rootdir = e.root, anonymous = true})
    local source = path.join(e.backend, "signature.rs")
    local digest = e.files.file_hash(source)
    local work = e.files.unique(e.signature_work or e.temp)
    local binary = path.join(work, "windows-signature.exe")
    local record = install.verify(e, false, {rust = true})
    assert(e.linker == e.lld, "unexpected signature check linker")
    e.invoke(e, e.rustc, {"--edition", "2024", "--target", e.target_triple, "-C", "link-self-contained=yes",
        "-C", "linker=" .. e.linker, "-C", "link-arg=-Xlink=-lldignoreenv", source, "-o", binary}, {curdir = work})
    assert(e.files.file_hash(source) == digest and record == install.verify(e, false, {rust = true}),
           "signature checker inputs changed")
    return {source = source, digest = digest, binary = binary, sha = e.files.file_hash(binary), work = work}
end

function system_library(e, name)
    assert(name:match("^[%w_%-][%w_.%-]*%.dll$"), "invalid system DLL name")
    local file = path.join(e.system_directory, name)
    if not os.isfile(file) or os.islink(file) then return false end
    if not e.signature_check then e.signature_check = prepare_signature_check(e) end
    local check = e.signature_check
    local function unchanged()
        assert(e.files.file_hash(check.source) == check.digest and e.files.file_hash(check.binary) == check.sha,
               "signature checker changed")
    end
    unchanged()
    local answer = e.invoke(e, check.binary, {e.system_directory, name}, {curdir = check.work})
    unchanged()
    answer = answer:trim()
    assert(answer == "os" or answer == "other", "invalid OS signature verdict")
    return answer == "os"
end
