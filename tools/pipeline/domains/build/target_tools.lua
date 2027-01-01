-- Exercise the real installation verifier. No executable is taken from a fixture.
local function modules(ctx)
    local opts = {rootdir = ctx.root, anonymous = true}
    return import("tools.pipeline.domains.build.target_fixtures", opts),
           import("tools.pipeline.domains.build.files", opts),
           import("tools.pipeline.domains.build.installation", opts)
end

local function package_fixture(f, files, dir, probe)
    local source = f.put(dir, "downloads/control.tar", "control")
    local pin = {Url = "https://example.invalid/control.tar", Hash = files.file_hash(source), Strip = 0, Probe = probe}
    local root = path.join(dir, "tool")
    local e = {data = dir, files = files, downloads = path.directory(source), tar = "fixture",
               packages = {control = pin}, paths = {control = root}, starts = 0}
    e.invoke = function(current, program, args)
        assert(program == current.tar and args[1] == "-xf" and args[2] == source and args[3] == "-C")
        current.starts = current.starts + 1
        if current.fault == "installer" then raise("injected installer failure") end
        f.put(args[4], probe, "new")
        if current.fault == "publication" then current.staged = args[4] end
    end
    -- Fail the verifier only after the replacement has reached its final name.
    e.files = {file_hash = files.file_hash, fingerprint = files.fingerprint, entries = function(folder)
        if e.staged and folder == root and not os.exists(e.staged) and os.isdir(root) then
            e.staged = nil
            raise("injected publication failure")
        end
        return files.entries(folder)
    end}
    return e, root, pin.Hash .. " 0"
end

local function verify(installation, e, install)
    return installation.verify(e, install, {control = true})
end

local function record_case(ctx, f, files, installation, spec, dir)
    local e, root, marker = package_fixture(f, files, dir, "lib/libc/advapi32.def")
    local initial = verify(installation, e, true)
    assert(e.starts == 1 and initial == verify(installation, e, false))
    local action, location = spec.action, path.join(root, spec.file)
    local function check_record()
        f.equal(f.differences(files, root, marker), spec.expected)
        if #spec.expected == 0 then assert(verify(installation, e, false) == initial)
        else f.refuse(function() verify(installation, e, false) end, "tool record", "tool inventory", "tool count", "linked", "folder") end
        assert(e.starts == 1, "verification started an installer")
    end
    if action == "pins" then e.packages.control.Strip, marker = 1, e.packages.control.Hash .. " 1"
    elseif action == "missing" then os.mv(root, root .. ".saved")
    elseif action == "overwrite" then f.put(root, spec.file, "nex")
    elseif action == "remove" then os.mv(location, path.join(dir, "removed"))
    elseif action == "add" then f.put(root, spec.file)
    elseif action == "hidden" then
        local binding = import("build", {rootdir = path.join(ctx.root, "tools/pipeline/backends", ctx.host), anonymous = true})
        assert(#spec.expected == 1 and spec.expected[1] == "extra " .. spec.file)
        spec.expected = {"extra " .. binding.hidden_fixture(ctx,f,root,spec.file)}
    elseif action == "link" then
        local file = f.put(dir, "elsewhere/file")
        return f.linked(ctx, dir, path.directory(file), location, "file", check_record)
    else assert(action == "intact", "unknown record fixture") end
    check_record()
end

local function public_setup_refusal(ctx, f, root, inputs, reason)
    local pipeline = "tools/pipeline/"
    for _,name in ipairs({"core/platform.lua","backends/" .. ctx.host .. "/platform.lua","domains/build/installation.lua"}) do
        local relative = pipeline .. name
        f.put(root,relative,io.readfile(path.join(ctx.root,relative),{encoding="binary"}))
    end
    f.put(root,pipeline .. "domains/build/environment.lua",
        "function resolve() raise('Setup resolved its environment before refusing') end")
    local build = import("tools.pipeline.core.build",{rootdir=ctx.root,anonymous=true})
    f.refuse(function()
        build.run({root=root, host=ctx.host, target=ctx.target, host_arch=ctx.host_arch,
                   target_arch=ctx.target_arch, command="setup", offline=true, inputs=inputs})
    end,reason)
    local data = path.join(root,".data")
    assert(not os.exists(data) and not os.islink(data),"Refused setup created its data root")
end

local function publication(ctx, f, files, installation, spec, dir)
    if spec.id == "install-keeps-old-on-failure" then
        local function unexpected()
            raise("Invalid setup passed the input guard")
        end
        local e = {data = dir, files = {exclusive = unexpected}, invoke = unexpected}
        f.refuse(function()
            installation.run({command = "setup", offline = true, inputs = spec.invalidSetup}, e)
        end, "PopulateCargo must be boolean")
        assert(e.fetch == nil, "Invalid setup changed the installer state")
        public_setup_refusal(ctx,f,path.join(dir,"invalid-setup"),spec.invalidSetup,"PopulateCargo must be boolean")
        local last = assert(spec.lateLockedProject)
        for _,missing in ipairs({"Cargo.toml","Cargo.lock"}) do
            local root = path.join(dir,"missing-" .. missing)
            for _,project in ipairs(spec.earlierLockedProjects) do
                f.put(root,path.join(project,"Cargo.toml"))
                f.put(root,path.join(project,"Cargo.lock"))
            end
            local present = missing == "Cargo.toml" and "Cargo.lock" or "Cargo.toml"
            f.put(root,path.join(last,present))
            e.root = root
            local request = {root = root, command = "setup", offline = true, inputs = {PopulateCargo = true}}
            local reason = "missing locked project " .. last .. "/Cargo.toml"
            f.refuse(function() installation.preflight(request) end, reason)
            f.refuse(function() installation.run(request, e) end, reason)
            assert(e.fetch == nil, "Missing locked project changed the installer state")
            public_setup_refusal(ctx,f,root,request.inputs,reason)
        end
    end
    local e, root = package_fixture(f, files, dir, spec.new or spec.old)
    if spec.new then
        f.put(root, spec.old)
        local kept = f.put(dir, "elsewhere/" .. spec.unrelated[1], "kept")
        local half = f.put(dir, "tool.partial/" .. spec.unrelated[2], "partial")
        f.linked(ctx, dir, path.directory(kept), path.join(root, "linked"), spec.unrelated[1], function()
            local record = verify(installation, e, true)
            f.equal(files.entries(root), {".record", spec.new})
            assert(io.readfile(path.join(root, spec.new)) == "new")
            assert(record == verify(installation, e, true) and e.starts == 1, "recorded tool installed twice")
        end, function()
            local relocated
            for _, backup in ipairs(os.dirs(root .. ".*.partial.replaced")) do
                assert(not os.islink(backup), "linked fixture backup")
                local candidate = path.join(backup, "linked")
                if os.islink(candidate) then
                    assert(not relocated, "ambiguous fixture backup link")
                    relocated = candidate
                end
            end
            return relocated
        end)
        assert(io.readfile(kept) == "kept" and io.readfile(half) == "partial", "unrelated input changed")
    else
        local original = verify(installation, e, true)
        for _, fault in ipairs(spec.faults) do
            local before = e.starts
            e.packages.control.Strip, e.fault = 1, fault
            if fault == "busy writer" then
                f.put(dir, "tool.install", "busy")
                f.refuse(function() verify(installation, e, true) end, "unfinished installation", "busy", "already owned")
                assert(before == e.starts, "competing writer entered")
                os.mv(root .. ".install", root .. ".busy-evidence")
            else
                local expected = "injected " .. fault .. " failure"
                f.refuse(function() verify(installation, e, true) end, expected)
                assert(before + 1 == e.starts, "fault path did not enter installer")
            end
            e.packages.control.Strip = 0
            assert(verify(installation, e, false) == original, "previous installation changed")
        end
    end
end

function toolchain(f, files, dir)
    local rust, bin = path.join(dir, "rust"), path.join(dir, "bin")
    local shim = f.put(dir, "shim.rs")
    local tag, component = "1-target", files.digest("component")
    local marker = tag .. " compiler=" .. component
    local linker = "lib/rustlib/target/bin/rust-lld.exe"
    local function recorded(folder, pin, members)
        local lines = {pin}
        for _, name in ipairs(members) do
            local file = f.put(folder, name)
            table.insert(lines, files.file_hash(file) .. "  " .. name)
        end
        f.put(folder, ".record", table.concat(lines, "\n") .. "\n")
    end
    recorded(rust, marker, {"bin/rustc.exe", "bin/cargo.exe", "bin/rustdoc.exe", linker,
        "lib/rustlib/target/lib/libcore-control.rlib", "lib/rustlib/wasm32-unknown-unknown/lib/libcore-control.rlib"})
    local wrapper = tag .. " " .. files.file_hash(path.join(rust,".record")) .. " " .. files.file_hash(shim)
    recorded(bin, wrapper, {"zig-cc.exe", "zig-cxx.exe", "zig-ar.exe"})
    local e = {data = dir, files = files, rust = rust, bin = bin, shim = shim, exe_suffix = ".exe",
        cargo = path.join(rust, "bin/cargo.exe"), rustc = path.join(rust, "bin/rustc.exe"), lld = path.join(rust, linker),
        target_triple = "target", version = "1", packages = {}, binding = {shims = true},
        pins = {Archives = {compiler = {Sha256 = component}}}, envs = {RUSTDOC = path.join(rust, "bin/rustdoc.exe")}}
    e.root = path.join(dir, "checkout")
    e.output, e.cargo_home = path.join(e.root, ".data/build"), path.join(e.root, ".data/home")
    os.mkdir(e.output)
    os.mkdir(e.cargo_home)
    return e, marker, wrapper, linker, tag
end

local function compiler(ctx, f, files, installation, spec, dir)
    local e, marker, wrapper, linker, tag = toolchain(f, files, dir)
    local rust, bin = e.rust, e.bin
    local commands = spec.commands or {spec.arguments}
    local starts = {}
    local bindings = import("tools.pipeline.domains.build.target_bindings", {rootdir = ctx.root, anonymous = true})
    local caller = bindings.boundary(ctx, f, dir)
    local common = import("tools.pipeline.domains.backlog.common", {rootdir = ctx.root, anonymous = true})
    local guest
    if spec.action == "guest" or spec.action == "linker" then
        local source = io.readfile(path.join(ctx.root, "tools/pipeline/domains/backlog/guest_compile.lua"))
        f.put(dir, "guest_fixture.lua", source .. "\nfunction fixture(...) return direct(...) end\n")
        guest = import("guest_fixture", {rootdir = dir, anonymous = true, nocache = true})
    end
    e.invoke = function(current, program, argv)
        assert(current == e and (program == e.cargo or program == e.rustc or program == e.lld), "unexpected compiler fixture invocation")
        table.insert(starts, table.concat(argv, " "))
        return "fixture version", ""
    end
    local function start(argv)
        if argv[1] == "--version" then
            local workspace = import("tools.pipeline.domains.build.workspace", {rootdir = ctx.root, anonymous = true})
            local before = #starts
            workspace.versions(ctx, e, {build = {}})
            assert(starts[before + 1] == "--version" and #starts == before + 2, "version request changed")
        elseif argv[1] == "guest" then
            local request = {root = ctx.root, backlog_env = e}
            local function checked(current, name, flags)
                assert(name == "rustc" and common.tool(current, "rust") == rust, "unrecorded compiler")
                e.invoke(e, e.rustc, flags)
            end
            guest.fixture(request, {build_env = common.build_env, checked = checked}, "rust", dir,
                          path.join(dir, "guest.wasm"), dir)
        else caller.invoke(ctx, e, argv) end
    end
    for _, argv in ipairs(commands) do start(argv) end
    local action = spec.action
    if action == "version" then
        local reported = "host: target\r\nrelease: 1\r\n"
        installation.check_version(e, reported)
        for _, invalid in ipairs({"host: target-other\nrelease: 1", "host: target\nrelease: 10",
                                  "host: target\nrelease: 1-dev", "release: 1"}) do
            f.refuse(function() installation.check_version(e, invalid) end, "Rust target or release mismatch")
        end
        f.refuse(function() installation.check_version(e, reported .. "host: target\n") end, "duplicate Rust version field")
    end
    local function check_compiler()
        local actual = f.differences(files, rust, marker)
        for _, issue in ipairs(f.differences(files, bin, wrapper)) do table.insert(actual, issue) end
        f.equal(actual, spec.expected)
        for _, argv in ipairs(commands) do
            if #spec.expected == 0 then start(argv)
            else f.refuse(function() start(argv) end, "tool record", "tool inventory", "tool count", "linked") end
        end
        local expected = action == "version" and 2 or #commands * (#spec.expected == 0 and 2 or 1)
        assert(#starts == expected, "wrong compiler start count")
    end
    if action == "remove-record" or action == "guest" or action == "version" then
        os.mv(path.join(rust, ".record"), path.join(dir, "saved-record"))
    elseif action == "pins" then
        e.pins.Archives.compiler.Sha256 = files.digest("different")
        marker = tag .. " compiler=" .. e.pins.Archives.compiler.Sha256
    elseif action == "compiler" or action == "linker" then
        local name = action == "compiler" and "bin/rustc.exe" or linker
        f.put(rust, name, "changed")
        f.put(rust, path.join(path.directory(name), "foreign.dll"))
    elseif action == "shim" then f.put(bin, "zig-cc.exe", "changed")
    elseif action == "toolchain-link" or action == "linker-link" then
        local location = action == "toolchain-link" and rust or path.join(rust, "lib/rustlib")
        local saved = path.join(dir, "original")
        local witness = action == "toolchain-link" and ".record" or "target/bin/rust-lld.exe"
        assert(not os.exists(saved) and not os.islink(saved), "displaced compiler fixture already exists")
        os.mv(location, saved)
        f.with_cleanup(function()
            f.linked(ctx, dir, saved, location, witness, check_compiler)
        end, function()
            assert(not os.exists(location) and not os.islink(location), "cannot restore compiler fixture over link")
            os.mv(saved, location)
        end)
        return
    else assert(action == "intact", "unknown compiler fixture") end
    check_compiler()
    if action == "pins" then
        -- Repair just the compiler pin in this fixture. The old shim still
        -- belongs to the previous compiler inventory under the same tag.
        local record = path.join(rust,".record")
        local contents = io.readfile(record)
        local newline = assert(contents:find("\n",1,true))
        f.put(rust,".record",marker .. contents:sub(newline))
        local reason = f.refuse(function() installation.verify(e,false,{rust=true}) end,"different pins or tool count")
        assert(reason:find(path.join(bin,".record"),1,true),"stale wrapper did not trigger refusal")
    end
end

function check(ctx, row, spec, dir)
    local f, files, installation = modules(ctx)
    if row.id:match("^record%-") then record_case(ctx, f, files, installation, spec, dir)
    elseif spec.old then publication(ctx, f, files, installation, spec, dir)
    elseif spec.groups then
        local build = import("tools.pipeline.core.build", {rootdir = ctx.root, anonymous = true})
        local e = build.env(ctx)
        assert(e.pins and e.binding.shims and not table.empty(e.packages), "missing installed tool groups")
        assert(installation.verify(e, false), "no installation fingerprint")
    else compiler(ctx, f, files, installation, spec, dir) end
    return true
end
