-- Native binaries, compiler environment and process handling belong to Build.
-- Guest suites only select recorded tools and bind their output to a case.
local data = import("data",{rootdir=path.join(os.projectdir(),"tools/pipeline/core"),anonymous=true})
local files = import("files",{rootdir=path.join(os.projectdir(),"tools/pipeline/domains/build"),anonymous=true})

function lines(text)
    local result = {}
    for line in (text:gsub("\r\n","\n") .. "\n"):gmatch("([^\n]*)\n") do result[#result+1] = line end
    if result[#result] == "" then table.remove(result) end
    return result
end

function sha256(file) return files.file_hash(file) end
function digest(text) return files.digest(text) end
function read_json(file) return data.read(file) end
function write_json(file, value)
    os.mkdir(path.directory(file))
    data.write(file, value)
end

function snapshot(ctx, paths)
    return files.fingerprint(files.snapshot(ctx.root, paths))
end

function host(ctx)
    local platform = import("platform",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true})
    local spec = platform.resolve(ctx.root,ctx.host,ctx.target,ctx.host_arch,ctx.target_arch)
    assert(spec.can_execute and ctx.offline == true,"Native evidence requires an offline test on its own target")
    assert(path.absolute(os.projectdir()) == path.absolute(ctx.root),"Native checkout differs from Xmake root")
    if os.getenv("WRECKSHOP_VALIDATION_SLOT") then
        import("refusal",{rootdir=path.join(ctx.root,"tools/pipeline/domains/backlog"),anonymous=true}).admit(ctx)
    end
    return spec
end

function backend(ctx)
    return import("backlog",{rootdir=path.join(ctx.root,"tools/pipeline/backends",host(ctx).host),anonymous=true})
end

function option(key,value,ctx)
    if key == "Offline" then return value == true end
    if key == "Linker" then return type(value)=="string" and path.is_absolute(value) end
    if key == "LinkerSha256" then return type(value)=="string" and #value==64 and value:match("^%x+$") ~= nil end
    return ctx and backend(ctx).option(key,value) or false
end

function guest_records(ctx,pins)
    assert(backend(ctx).capabilities().external_guest_tools and data.is_object(pins) and not table.empty(pins),
           "Expected a nonempty record map for externally installed guest tools")
    local allowed = {wasi=true,zig=true,odin=true,c3=true,node=true,binaryen=true,asc=true,long=true,
        luau=true,luauc=true,dotnet=true,monosdk=true,monowasi=true,monotargets=true}
    for name,pin in pairs(pins) do
        assert(allowed[name] and type(pin)=="string" and #pin==64 and pin:match("^%x+$"),
               "Unrecognized guest tool or malformed record digest " .. tostring(name))
    end
    return true
end

function build_env(ctx)
    if not ctx.backlog_env then
        host(ctx)
        local build = import("build",{rootdir=path.join(ctx.root,"tools/pipeline/core"),anonymous=true})
        if os.getenv("WRECKSHOP_VALIDATION_SLOT") then
            assert(ctx.name == "native-world" or ctx.name == "native-abi",
                   "A layout selector cannot acquire a native toolchain")
            build.env(ctx)
            raise("A layout refusal unexpectedly returned a build environment")
        end
        ctx.backlog_env = build.env(ctx)
    end
    return ctx.backlog_env
end

-- Mirror the engine identity used by the original world freshness check:
-- staged object IDs, unstaged binary changes and new, non-ignored files.
function engine(ctx)
    local env = build_env(ctx)
    local program = assert(env.git, "missing backend Git")
    local function git(args)
        assert(not ctx.cancelled(), "engine snapshot cancelled")
        local capture = path.join(env.temp, "engine-" .. hash.uuid4() .. ".stdout")
        -- Read the retained stdout ourselves. The generic process result uses
        -- an empty placeholder that cannot distinguish a missing read.
        env.invoke(env, program, table.join({"-C", ctx.root, "--no-optional-locks"}, args, {"--", "engine"}),
                   {stdout=capture,binary=true})
        assert(os.isfile(capture) and not os.islink(capture), "missing or linked engine Git capture")
        local text = io.readfile(capture,{encoding="binary"})
        assert(type(text) == "string", "failed to read engine Git capture")
        os.rm(capture)
        return digest(text), text
    end
    local index, entries = git({"ls-files", "-s", "-z"})
    assert(#entries > 0, "empty engine index")
    local changes = git({"diff", "--binary", "--no-ext-diff", "--no-textconv"})
    local additions, names = git({"ls-files", "-z", "--others", "--exclude-standard"})
    local inputs = {index, changes, additions}
    for name in names:gmatch("([^%z]+)%z") do
        assert(not ctx.cancelled() and name:match("^engine/"), "unexpected engine input or cancellation")
        table.insert(inputs, sha256(path.join(ctx.root, name)))
    end
    return digest(table.concat(inputs, "\n"))
end

-- Bind a producer to the retained invocation, both streams and the actual
-- start and exit. A replay must read the same bytes as the original child.
function process_proof(dir)
    assert(not os.islink(dir),"Linked native evidence " .. dir)
    local hashes = {}
    for _,file in ipairs({"command.json","started.json","exit.json","stdout.log","stderr.log"}) do
        hashes[#hashes+1] = sha256(path.join(dir,file))
    end
    return digest(table.concat(hashes,"\n"))
end

-- A platform with no built-in archive for a language may use an explicitly
-- pinned SDK under its own data root. The caller supplies the record digest
-- independently. Never learn the expected hash from the installed tools.
local function extra_sdk(ctx,e,key)
    local pins = ctx.inputs.GuestToolRecords
    local expected = pins and pins[key]
    local nodes = {asc="assemblyscript",binaryen="binaryen",long="long"}
    local folder = nodes[key] and path.join(e.data,"tools/assemblyscript/node_modules",nodes[key]) or
                   path.join(e.data,"tools",key)
    local record = path.join(folder,".record")
    assert(type(expected) == "string" and #expected == 64 and sha256(record) == expected:upper(),
           "Need the original GuestToolRecords digest for " .. key)
    local rows = lines(io.readfile(record,{encoding="binary"}))
    local inventory = {}
    for _, name in ipairs(files.entries(folder)) do
        if name ~= ".record" then inventory[#inventory+1] = sha256(path.join(folder,name)) .. "  " .. name end
    end
    assert(#inventory > 0 and #rows == #inventory + 1 and #rows[1] > 0,"SDK file count differs " .. key)
    table.remove(rows,1)
    table.sort(rows)
    table.sort(inventory)
    for i, item in ipairs(inventory) do assert(rows[i] == item,"Changed SDK file in " .. key) end
    return folder
end

function tool(ctx,key)
    assert(key:match("^[a-z0-9]+$"),"Invalid SDK key")
    local e = build_env(ctx)
    ctx.backlog_tools = ctx.backlog_tools or {}
    if not ctx.backlog_tools[key] then
        local root
        if key == "rust" or e.packages[key] then
            local install = import("installation",{rootdir=path.join(ctx.root,"tools/pipeline/domains/build"),anonymous=true})
            install.verify(e,false,{[key]=true})
            root = key == "rust" and e.rust or e.paths[key]
        else
            root = extra_sdk(ctx,e,key)
        end
        ctx.backlog_tools[key] = root
        if key == "odin" then e.envs.ODIN_ROOT = root end
        if key == "dotnet" then e.envs.DOTNET_ROOT = root end
        if key == "zig" then e.envs.ZIG_LIB_DIR = path.join(root,"lib") end
    end
    return ctx.backlog_tools[key]
end

local aliases = {
    rustc={"rust","bin/rustc"}, clang={"wasi","bin/clang"}, ["clang++"]={"wasi","bin/clang++"},
    zig={"zig","zig"}, odin={"odin","odin"}, c3c={"c3","c3c"}, node={"node","node"},
    dotnet={"dotnet","dotnet"}, ["luau-compile"]={"luauc","luau-compile"}
}

function program(ctx,name)
    local spec = assert(aliases[name], "Unregistered compiler " .. name)
    local binary = path.join(tool(ctx,spec[1]),spec[2] .. host(ctx).exe_suffix)
    assert(os.isfile(binary) and not os.islink(binary), "Missing native compiler " .. binary)
    return binary
end

-- Every compiler invocation has a retained command digest and executable
-- identity, including compound reactor builds that run more than one tool.
local function identity(ctx,e,name,exe,argv)
    local signature = {program=path.filename(exe), executable_sha256=sha256(exe),
                       argv_sha256=digest(table.concat(argv,"\0"))}
    local sdk = aliases[name] and aliases[name][1] or (name == "cargo" and "rust")
    if sdk then
        signature.sdk = sdk
        signature.sdk_sha256 = sha256(path.join(tool(ctx,sdk),".record"))
    end
    if sdk == "node" or sdk == "dotnet" or sdk == "wasi" then
        signature.dependencies = {}
        for key,root in pairs(ctx.backlog_tools) do
            signature.dependencies[key] = sha256(path.join(root,".record"))
        end
    end
    local linker
    if sdk == "wasi" then linker = path.join(tool(ctx,"wasi"),"bin","wasm-ld" .. e.exe_suffix)
    elseif name == "rustc" then linker = e.lld
    elseif name == "cargo" then linker = assert(e.linker,"Unbound Cargo linker")
    end
    if linker then
        signature.linker = path.filename(linker)
        signature.linker_sha256 = sha256(linker)
    end
    return signature
end

-- The CLI integration harness launches the separate normal binary provided
-- by Cargo through CARGO_BIN_EXE_wreckshop-worker.
function cli_worker(ctx,item,output,triple,observed,suffix)
    if item.reason ~= "compiler-artifact" or item.target.name ~= "wreckshop-worker" or
       item.profile.test ~= false then return observed end
    -- Reading retained Cargo evidence must not acquire a workspace. The caller
    -- supplies the suffix from its already bound target.
    assert(type(suffix) == "string","Missing worker target suffix")
    local image = path.join(output,triple,"debug","wreckshop-worker" .. suffix)
    assert(not observed and #item.features == 0 and table.concat(item.target.kind,",") == "bin" and
           path.absolute(item.target.src_path,ctx.root) == path.join(ctx.root,"game/runtime/addon-worker/src/main.rs") and
           type(item.executable) == "string" and path.absolute(item.executable,ctx.root) == image and
           os.filesize(image) > 0,"Missing, duplicate or displaced CLI worker")
    return {path=image,sha256=sha256(image)}
end

function checked(ctx,name,argv,label,opt)
    opt = opt or {}
    local fixture
    if ctx.slot or ctx.data_root or (ctx.backlog_env and ctx.backlog_env.slot) or
       os.getenv("WRECKSHOP_VALIDATION_SLOT") or os.getenv("WRECKSHOP_VALIDATION_JOB") or
       os.getenv("WRECKSHOP_VALIDATION_DATA") or os.getenv("WRECKSHOP_VALIDATION_STEP") then
        local domain = path.join(os.projectdir(),"tools/pipeline/domains/backlog")
        fixture = import("guest_timeout",{rootdir=domain,anonymous=true}).bind(ctx,name,argv,label,opt)
    end
    assert(not ctx.cancelled(),ctx.name .. " cancelled before " .. label)
    assert(label:match("^[%w_.-]+$") and not label:find("..",1,true),"Invalid native task name")
    local e = build_env(ctx)
    local exe = name == "cargo" and e.cargo or (path.is_absolute(name) and name or program(ctx,name))
    local relative = path.relative(exe,path.join(ctx.root,".data")):gsub("\\","/")
    assert((exe == e.linker or not relative:find("..",1,true) and not path.is_absolute(relative)) and
        os.isfile(exe) and not os.islink(exe),"Executable outside native outputs or unavailable")
    -- The missing control must hit the same availability check as a real worker.
    assert(not fixture or not fixture.missing,"Missing control changed during admission")
    local dir = path.join(ctx.work_dir,"native-logs",label)
    assert(not os.exists(dir) and not os.islink(dir),"Preserving previous native output " .. dir)
    if fixture then
        assert(dir == fixture.logs,"Displaced timeout log path")
        files.directory(dir)
    else
        os.mkdir(dir)
    end
    local function receipt(file,record)
        if fixture then
            assert(os.isdir(dir),"Missing timeout log path")
            files.directory(dir) -- Recheck ancestors after the child exits, including on cancellation.
            local target = path.join(dir,file)
            assert(not os.exists(target) and not os.islink(target),"Reused timeout receipt")
        end
        write_json(path.join(dir,file),record)
    end
    local out,err = path.join(dir,"stdout.log"),path.join(dir,"stderr.log")
    local info = identity(ctx,e,name,exe,argv)
    if fixture then info.fixture = fixture.identity end
    receipt("command.json",info)
    local observed = {started=false}
    local options = {stdout=out,stderr=err,envs=opt.envs,curdir=opt.cwd or ctx.root,timeout=opt.timeout,
        started=function()
            observed.started,observed.start_time = true,os.time()
            receipt("started.json",observed)
        end,
        expired=function()
            observed.timed_out = true
        end,
        exited=function(code)
            observed.exit_code,observed.status,observed.timed_out = code,code,false
        end}
    if name == "cargo" and ctx.native_case_assertion and not fixture and not ctx.diagnostic and
       ctx.name == "native-rust-server" and ctx.scope == "case" then
        options.native_case_assertion = ctx.native_case_assertion
        options.case_assertion_settled = function(image,digest)
            observed.case_assertion = {filter=ctx.native_case_assertion.filter,harness=image,harness_sha256=digest}
        end
    end
    local stdout,stderr,failed
    try {
        function()
            if fixture then
                stdout,stderr = fixture.capture(options,observed)
            elseif name == "cargo" then
                local cargo = import("cargo",{rootdir=path.join(ctx.root,"tools/pipeline/domains/build"),anonymous=true})
                stdout,stderr = cargo.invoke(ctx,e,argv,options)
            else
                stdout,stderr = e.invoke(e,exe,argv,options,observed)
            end
        end,
        catch {function(reason) failed=tostring(reason) end}
    }
    observed.finished = os.time()
    if observed.started and observed.exit_code == nil then
        observed.interrupted = true
    end
    receipt("exit.json",observed)
    if observed.case_assertion and ctx.defer_native_assertion_receipt then
        ctx.defer_native_assertion_receipt(function()
            try {
                function()
                    assert(failed and observed.exit_code == 101 and not observed.timed_out and not observed.interrupted and
                           not ctx.cancelled(), "Native assertion did not settle cleanly")
                    local work = path.join(ctx.work_dir,"rust-server")
                    local request = read_json(path.join(work,"request.json"))
                    assert(request.profile == "server" and request.scope == "case" and #request.cases == 1 and
                           request.cases[1].filter == observed.case_assertion.filter,
                           "Native assertion disagrees with the selected request")
                    local case = request.cases[1]
                    assert(case.id:match("^[a-z0-9][a-z0-9%-]*$"), "Invalid native case identity")
                    case.result,case.diagnostic = "fail",false
                    case.harness,case.harness_sha256 = observed.case_assertion.harness,observed.case_assertion.harness_sha256
                    case.failureKind = "case-assertion"
                    write_json(path.join(work,case.id,"result.json"),case)
                    receipt("resume-cleanup.json",{verified=true,drained=true,caseId=case.id,
                            commandSha256=sha256(path.join(dir,"command.json")),exitSha256=sha256(path.join(dir,"exit.json"))})
                end,
                catch {function(reason)
                    wprint("Native assertion proof unavailable: %s", tostring(reason))
                end}
            }
        end)
    end
    if failed then raise("%s/%s failed in %s: %s",ctx.name,label,dir,failed) end
    assert(observed.started and observed.exit_code == 0 and not ctx.cancelled() and
           info.executable_sha256 == sha256(exe),ctx.name .. "/" .. label .. " incomplete or changed")
    if ctx.backlog_producers then
        ctx.backlog_producers[label] = process_proof(dir)
    end
    return stdout,stderr
end
