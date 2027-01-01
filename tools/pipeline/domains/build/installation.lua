local function sorted(map)
    local keys = {}
    for key in pairs(map) do table.insert(keys,key) end
    table.sort(keys)
    return keys
end

local function checked(e, source, sha)
    assert(os.isfile(source) and not os.islink(source), "missing or linked archive " .. source)
    local value = #sha == 64 and e.files.file_hash(source) or e.binding.sha512(e,source,e.invoke)
    assert(value == sha:upper(), "archive digest mismatch " .. source)
end

local function archive(e,url,sha,name)
    assert(url:match("^https://") and sha:match("^%x+$") and (#sha == 64 or #sha == 128), "invalid archive pin")
    name = name or url:match("([^/]+)$")
    assert(name:match("^[%w_.%-]+$") and name ~= "." and name ~= "..", "unsafe archive name")
    local file = path.join(e.downloads,name)
    if not os.isfile(file) then
        assert(e.fetch, "missing offline archive " .. name)
        local partial = file .. "." .. hash.uuid4() .. ".partial"
        e.invoke(e,e.curl,{"--disable","--fail","--silent","--show-error","--location","--proto","=https",
            "--proto-redir","=https","--retry","2","--output",partial,url})
        checked(e,partial,sha)
        assert(not os.exists(file) and not os.islink(file),"concurrent archive writer")
        os.mv(partial,file)
        if e.bootstrap_archives then e.bootstrap_archives[name] = sha:upper() end
    end
    checked(e,file,sha)
    return file
end

local function record(e,folder,marker,write)
    local file = path.join(folder,".record")
    local rows = {marker}
    for _,name in ipairs(e.files.entries(folder)) do
        if name ~= ".record" then
            assert(not name:find("[\r\n]"), "invalid recorded filename")
            table.insert(rows,e.files.file_hash(path.join(folder,name)) .. "  " .. name)
        end
    end
    assert(#rows > 1, "empty tool record " .. folder)
    if write then
        assert(not os.exists(file), "unexpected tool record in archive")
        io.writefile(file,table.concat(rows,"\n") .. "\n")
    end
    local actual = {}
    assert(os.isfile(file) and not os.islink(file), "missing tool record " .. file)
    for line in io.readfile(file):gmatch("[^\r\n]+") do table.insert(actual,line) end
    assert(#actual == #rows and actual[1] == marker, "different pins or tool count " .. file)
    table.remove(rows,1); table.remove(actual,1)
    table.sort(rows); table.sort(actual)
    for i,line in ipairs(rows) do assert(actual[i] == line, "changed tool inventory " .. file .. " at " .. line:sub(67)) end
    return e.files.file_hash(file)
end

local function ensure(e,folder,marker,installer)
    local parent = path.directory(folder)
    while parent and #parent >= #e.data do
        assert(not os.islink(parent), "linked installation parent " .. parent)
        parent = path.directory(parent)
    end
    assert(not os.islink(folder) and (not os.exists(folder) or os.isdir(folder)), "invalid or linked tool destination")
    assert(not os.exists(folder .. ".install"), "unfinished installation " .. folder)
    if installer then
        local previous = os.isdir(folder)
        if previous then
            if e.slot_bootstrap then
                -- No repair of drift during a warm, selected qualification.
                return record(e,folder,marker,false)
            end
            local identity
            try {function () identity = record(e,folder,marker,false) end, catch {function () end}}
            if identity then return identity end
        end
        local prefix = folder
        if e.slot_bootstrap then
            assert(folder == e.rust,"unexpected selected Unix installation")
            local staging = path.join(e.data,"tools/staging")
            e.files.directory(staging)
            prefix = path.join(staging,"rust")
        end
        local stage = prefix .. "." .. hash.uuid4() .. ".partial"
        assert(not os.exists(stage) and not os.islink(stage),"installation stage already owned")
        os.mkdir(stage)
        installer(stage)
        local digest = record(e,stage,marker,true)
        assert(not os.exists(folder .. ".install") and not os.islink(folder), "concurrent tool installation")
        local saved = stage .. ".replaced"
        if previous then os.mv(folder,saved) end
        local failure
        try {
            function ()
                assert(not os.exists(folder) and not os.islink(folder), "concurrent tool installation")
                os.mv(stage,folder)
                assert(record(e,folder,marker,false) == digest,"changed installation")
            end,
            catch {function(err) failure = tostring(err) end}
        }
        if failure then
            if not os.exists(stage) and os.isdir(folder) then os.mv(folder,stage) end
            if previous and not os.exists(folder) then os.mv(saved,folder) end
            raise("%s",failure)
        end
        return digest
    end
    return record(e,folder,marker,false)
end

local function components(e)
    local pins, list = e.pins, {}
    if pins.Components then
        for key,sha in pairs(pins.Components) do
            local base = key == "wasm-std" and "rust-std" or key
            local target = key == "wasm-std" and "wasm32-unknown-unknown" or e.target_triple
            list[key] = {Url="https://static.rust-lang.org/dist/" .. pins.Date .. "/" .. base .. "-" .. e.version .. "-" .. target .. ".tar.xz",Sha256=sha}
        end
    elseif pins.Archives then
        for key,row in pairs(pins.Archives) do
            if key ~= "xmake" then list[key == "native-std" and "rust-std" or key] = row end
        end
    else
        local manifest = archive(e,pins.RustManifest,pins.RustManifestSha256)
        local sections,section = {},nil
        for line in io.readfile(manifest):gmatch("[^\r\n]+") do
            if line:sub(1,1) == "[" then
                section = {}
                sections[line] = section
            elseif section then
                local key,value = line:match('^(xz_%w+)%s*=%s*"([^"]+)"')
                if key then section[key] = value end
            end
        end
        for _,key in ipairs({"cargo","rustc","rust-std","wasm-std"}) do
            local base = key == "wasm-std" and "rust-std" or key
            local target = key == "wasm-std" and "wasm32-unknown-unknown" or e.target_triple
            local item = assert(sections["[pkg."..base..".target."..target.."]"], "missing Rust component " .. key)
            list[key] = {Url=assert(item.xz_url),Sha256=assert(item.xz_hash)}
        end
    end
    return list
end

-- Parent-side inventory for an offline, unpopulated selected host. This
-- reads the same pinned components as the installer without creating a cache.
function staged_components(e)
    assert(not e.fetch and not e.curl and not os.islink(e.downloads),"invalid offline installation inputs")
    local list = components(e)
    for _,key in ipairs({"rustc","cargo","rust-std","wasm-std"}) do
        local item = assert(list[key],"missing selected Rust component "..key)
        archive(e,item.Url,item.Sha256)
    end
end

local function rust(e,install)
    local list, keys = components(e), {e.version .. "-" .. e.target_triple}
    for _,name in ipairs(sorted(list)) do table.insert(keys,name .. "=" .. list[name].Sha256) end
    if e.pins.ImportLibraries then
        table.insert(keys,table.concat(e.pins.ImportLibraries," "))
        table.insert(keys,e.packages.zig.Hash)
    end
    local function check_rust(folder)
        for _,file in ipairs({e.cargo,e.rustc,e.lld,e.envs.RUSTDOC}) do
            local binary = path.join(folder,path.relative(file,e.rust))
            e.files.file_hash(binary)
            if e.explicit_target then assert(os.isexec(binary),"non-executable Rust component "..binary) end
        end
        for _,target in ipairs({e.target_triple,"wasm32-unknown-unknown"}) do
            assert(#os.files(path.join(folder,"lib/rustlib",target,"lib/libcore-*.rlib")) > 0,"missing Rust standard library " .. target)
            if e.explicit_target then
                assert(#os.files(path.join(folder,"lib/rustlib",target,"lib/libstd-*.rlib")) > 0,"missing libstd "..target)
            end
        end
        if e.pins.Components then
            e.files.file_hash(path.join(folder,"bin/rustfmt"..e.exe_suffix))
            local libs = path.join(folder,"lib/rustlib",e.target_triple,"lib")
            assert(#os.files(path.join(libs,"libstd-*.rlib"))>0,"missing Rust std")
            e.files.file_hash(path.join(libs,"self-contained/libunwind.a"))
            for _,name in ipairs(e.pins.ImportLibraries) do
                e.files.file_hash(path.join(libs,"self-contained/lib"..name..".a"))
            end
        end
    end
    local function extract(stage)
        for _,name in ipairs(sorted(list)) do
            local item = list[name]
            local component = ({["rust-std"]="rust-std-" .. e.target_triple,["wasm-std"]="rust-std-wasm32-unknown-unknown",rustfmt="rustfmt-preview"})[name] or name
            local member = assert(item.Url:match("/([^/]+)%.tar%.xz$")) .. "/" .. component
            local file = archive(e,item.Url,item.Sha256)
            e.invoke(e,e.tar,{"-xf",file,"-C",stage,"--strip-components","2",member})
        end
        if e.binding.complete_rust then e.binding.complete_rust(e,stage,e.invoke) end
        check_rust(stage)
    end
    local key = ensure(e,e.rust,table.concat(keys," "),install and extract)
    check_rust(e.rust)
    if e.binding.shims then
        -- The wrapper is compiled by this exact Rust installation. A pin
        -- change can replace rustc or its linker without changing the tag.
        local marker = keys[1] .. " " .. key .. " " .. e.files.file_hash(e.shim)
        local function check_shims(folder)
            for _,tool in ipairs({"zig-cc","zig-cxx","zig-ar"}) do e.files.file_hash(path.join(folder,tool .. e.exe_suffix)) end
        end
        key = key .. ensure(e,e.bin,marker,install and function (stage)
            e.binding.shims(e,stage,e.invoke)
            check_shims(stage)
        end)
        check_shims(e.bin)
    end
    if e.linker_hash then assert(e.files.file_hash(e.linker) == e.linker_hash, "linker changed") end
    return key
end

function verify(e,install,requested)
    local records = {}
    for _,name in ipairs(sorted(e.packages)) do
        if not requested or requested[name] then
            local pin = e.packages[name]
            local function check_package(folder)
                local probe = path.join(folder,pin.Probe)
                if path.filename(probe):find("*",1,true) then
                    local found = os.files(probe)
                    assert(#found > 0,"missing archive member " .. pin.Probe)
                    for _,file in ipairs(found) do e.files.file_hash(file) end
                else
                    e.files.file_hash(probe)
                end
            end
            local function extract(stage)
                local file = archive(e,pin.Url,pin.Hash,pin.FileName)
                local flags = {"-xf",file,"-C",stage}
                if pin.Strip > 0 then table.insert(flags,"--strip-components"); table.insert(flags,tostring(pin.Strip)) end
                e.invoke(e,e.tar,flags)
                check_package(stage)
            end
            records[name] = ensure(e,e.paths[name],pin.Hash .. " " .. pin.Strip,install and extract)
            check_package(e.paths[name])
        end
    end
    if not requested or requested.rust then records.rust = rust(e,install) end
    return e.files.fingerprint(records)
end

function check_version(e,version)
    local observed = {}
    for line in version:gmatch("[^\r\n]+") do
        local key,value = line:match("^([%w_%-]+):(.*)$")
        if key == "host" or key == "release" then
            assert(observed[key] == nil, "duplicate Rust version field " .. key)
            observed[key] = value
        end
    end
    assert(observed.host == " " .. e.target_triple and observed.release == " " .. e.version,
        "Rust target or release mismatch")
end

local cargo_manifests = {"Cargo.toml","tools/pipeline/domains/build/consumers_native/Cargo.toml",
    "tools/pipeline/domains/build/lifecycle-native/Cargo.toml","tools/pipeline/domains/launch/native/Cargo.toml",
    "tools/pipeline/domains/rendering/native/Cargo.toml","tools/pipeline/domains/gameplay/session/native/Cargo.toml",
    "tools/pipeline/domains/daybreak/native/Cargo.toml"}

local function locked_project(root,manifest)
    local location = path.join(root,manifest)
    assert(os.isfile(location) and os.isfile(path.join(path.directory(location),"Cargo.lock")),
        "missing locked project " .. manifest)
    return location
end

local function check_locked_projects(root)
    for _,manifest in ipairs(cargo_manifests) do locked_project(root,manifest) end
end

-- The public dispatcher can reject malformed setup inputs before resolving
-- an environment, which can otherwise create cache and output directories.
function preflight(ctx)
    assert(not (ctx.offline and ctx.inputs.Fetch), "offline mode forbids Fetch")
    local install = ctx.command == "setup"
    assert(install or not ctx.inputs.Fetch, "doctor is read-only")
    local populate = ctx.inputs.PopulateCargo
    assert(populate == nil or type(populate) == "boolean", "PopulateCargo must be boolean")
    assert(install or not populate, "PopulateCargo is a setup option")
    if populate then check_locked_projects(ctx.root) end
    return install,populate
end

function cold_root(ctx,files)
    assert(ctx.inputs.ColdBootstrap == true and ctx.command == "setup" and not ctx.subject and
        ctx.inputs.Fetch == true and not ctx.offline and not ctx.slot and not ctx.data_root and
        not ctx.slot_fixture and ctx.host == "windows" and ctx.target == "windows" and
        ctx.host_arch == "x86_64" and ctx.target_arch == "x86_64" and ctx.input_digest,
        "ColdBootstrap requires Windows x64 setup with --fetch and JSON inputs")
    local root = files.unique(path.join(ctx.root,".data/tmp/n0-bootstrap"))
    assert(#os.files(path.join(root,"*"),{hidden=true}) == 0 and
        #os.dirs(path.join(root,"*"),{hidden=true}) == 0, "cold bootstrap root is not empty")
    return root
end

function run(ctx,e)
    local install,populate = preflight(ctx)
    if ctx.inputs.ColdBootstrap ~= nil then
        assert(ctx.bootstrap_root and e.data == ctx.bootstrap_root and ctx.input_file and
            e.files.file_hash(ctx.input_file) == ctx.input_digest:upper(), "bootstrap inputs or data root changed")
    end
    e.fetch = install and ctx.inputs.Fetch == true
    local function action()
        if ctx.bootstrap_root then
            local tools = path.join(e.data,"tools")
            assert(not os.exists(tools) and not os.islink(tools) and
                #os.files(path.join(e.downloads,"*"),{hidden=true}) == 0 and
                #os.dirs(path.join(e.downloads,"*"),{hidden=true}) == 0,
                "cold bootstrap download and install roots must start empty")
            e.files.write_record(path.join(e.data,"start.json"), {
                schema=1, inputSha256=ctx.input_digest, downloads=e.downloads, install=tools
            })
            print("Cold bootstrap root %s",e.data)
            e.bootstrap_archives = {}
        end
        if populate then check_locked_projects(e.root) end
        local fingerprint = verify(e,install)
        local version = e.invoke(e,e.rustc,{"-vV"})
        check_version(e,version)
        if populate then
            local cargo = import("tools.pipeline.domains.build.cargo",{rootdir=ctx.root,anonymous=true})
            for _,manifest in ipairs(cargo_manifests) do
                local location = locked_project(e.root,manifest)
                -- Offline notices inspect the whole lock graph, including dependencies for other targets.
                local args = {"fetch","--locked","--manifest-path",location}
                if not e.fetch then table.insert(args,"--offline") end
                cargo.invoke(ctx,e,args)
            end
        end
        if e.bootstrap_archives then
            local names = e.files.entries(e.downloads)
            local count = #sorted(e.packages) + #sorted(e.pins.Components)
            assert(#names == count and #sorted(e.bootstrap_archives) == count, "unexpected cold bootstrap archive count")
            for _,name in ipairs(names) do
                checked(e,path.join(e.downloads,name),assert(e.bootstrap_archives[name],"unexpected archive " .. name))
            end
            assert(e.files.file_hash(ctx.input_file) == ctx.input_digest:upper(), "bootstrap inputs changed")
            e.files.write_record(path.join(e.data,"setup.json"), {
                schema=1, inputSha256=ctx.input_digest, target=e.target_triple,
                fingerprint=fingerprint, archives=e.bootstrap_archives,
                startSha256=e.files.file_hash(path.join(e.data,"start.json"))
            })
        end
        print("Recorded toolchain %s %s",e.target_triple,fingerprint)
        return fingerprint
    end
    if install then return e.files.exclusive(path.join(e.data,"locks/setup.lock"),action) end
    return action()
end
