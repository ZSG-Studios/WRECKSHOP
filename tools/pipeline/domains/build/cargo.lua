local function in_tree(file,root)
    local rel = path.relative(file,root):gsub("\\","/")
    return not path.is_absolute(rel) and rel ~= ".." and rel:sub(1,3) ~= "../"
end

local function config(e)
    for _,file in ipairs({path.join(e.root,".cargo/config"),path.join(e.cargo_home,"config"),
                          path.join(e.cargo_home,"config.toml")}) do
        assert(not os.exists(file) and not os.islink(file), "unexpected Cargo config " .. file)
    end
    local dir = path.directory(e.root)
    while dir and dir ~= "" do
        for _,name in ipairs({"config","config.toml"}) do
            local file = path.join(dir,".cargo",name)
            if os.exists(file) or os.islink(file) then
                local common = e.invoke(e,e.git,{"rev-parse","--path-format=absolute","--git-common-dir"}):trim()
                assert(name == "config.toml" and not os.islink(file) and not os.islink(path.directory(file))
                    and path.absolute(common) == path.absolute(path.join(dir,".git")), "unexpected ancestor cargo config " .. file)
                local head = e.invoke(e,e.git,{"-C",dir,"rev-parse","--verify","HEAD:.cargo/config.toml"})
                local actual = e.invoke(e,e.git,{"-C",dir,"hash-object","--",".cargo/config.toml"})
                assert(head == actual and #actual:trim() > 0, "changed shared Cargo config")
            end
        end
        local parent = path.directory(dir)
        if not parent or parent == dir or #parent >= #dir then break end
        dir = parent
    end
end

function arguments(e,argv,options,worker_root)
    assert(#argv > 0, "missing Cargo operation")
    local inspected,finish
    if e.slot and e.command == "test-live-fixtures" then
        assert(e.slot_driver and e.slot_driver.fixture_cargo, "Missing active fixture producer")
        inspected,finish = e.slot_driver.fixture_cargo(e,argv,options)
    elseif e.slot and argv[1] == "metadata" then
        assert(e.command == "layout" and e.slot_driver and e.slot_driver.metadata,
               "selected metadata requires an active layout case")
        inspected,finish = e.slot_driver.metadata(e,argv,options)
    end
    local output = e.output
    for _,value in ipairs(argv) do
        assert(value ~= "--%" and value ~= "--config" and not value:match("^%-%-config="),
               "forbidden Cargo override " .. (value == "--%" and "--%" or "--config"))
    end
    for i,arg in ipairs(argv) do
        if arg == "--" then break end
        local key = arg:match("^[^=]+")
        assert(arg:sub(1,2) ~= "-C" and key ~= "--build-dir"
            and key ~= "--artifact-dir" and key ~= "--out-dir" and key ~= "--lockfile-path", "forbidden Cargo override " .. key)
        if key == "--target-dir" or key == "--manifest-path" then
            local file = path.absolute(assert(arg:match("^[^=]+=(.*)$") or argv[i+1]),e.root)
            assert(in_tree(file,e.root) and not os.islink(file),"Cargo path outside project")
            if key == "--target-dir" then
                assert(in_tree(file,path.join(e.root,".data")), "Cargo outputs must be local to .data")
                if e.slot then assert(in_tree(file,e.data),"Cargo output leaves the validation slot") end
                output = file
            elseif e.slot then
                assert(file == inspected or file == path.join(e.root,"Cargo.toml") or
                    (e.private_slot and e.private_slot.authorize(file,argv,options)) or
                    file == path.join(e.root,"tools/pipeline/domains/build/consumers_native/Cargo.toml") or
                    ((e.command == "startup" or e.command == "catalog") and
                     file == path.join(e.root,"tools/pipeline/domains/launch/native/Cargo.toml")),
                    "unexpected validation manifest")
            end
        end
    end
    assert(not options.curdir or path.absolute(options.curdir) == e.root, "Cargo must start at project root")
    for k,v in pairs(options.envs or {}) do
        assert(k == "WRECKSHOP_TEST_ASSETS" or k == "WRECKSHOP_ASSET_ROOT" or k == "BEVY_ASSET_ROOT" or
            k:match("^WRECKSHOP_TEST_") or k == "RUST_BACKTRACE" or
            (k == "WRECKSHOP_WORKER_CHECK_ROOT" and worker_root ~= nil and v == worker_root and not e.slot) or
            (k == "CARGO_TARGET_DIR" and in_tree(v,path.join(e.root,".data"))), "unsupported Cargo environment " .. k)
        if k == "CARGO_TARGET_DIR" then output = v end
    end
    if e.slot then
        assert(in_tree(output,e.data) and in_tree(e.cargo_home,e.data),"outside validation Cargo path")
        for key,value in pairs(options.envs or {}) do
            if key ~= "RUST_BACKTRACE" then assert(in_tree(value,e.data),"validation asset path outside this slot") end
        end
    end
    return output,finish
end

local function harness_build_arguments(argv)
    local args,features = {},{}
    local defaults,json_output = true,false
    for i,arg in ipairs(argv) do
        if arg == "--" then break end
        if arg == "--no-run" then return end
        if arg == "--message-format=json" then json_output = true end
        if arg == "--no-default-features" then defaults = false end
        if arg == "--features" then
            for feature in assert(argv[i+1],"Missing Cargo feature list"):gmatch("[^,]+") do
                feature = feature:gsub("^wreckshop/","")
                assert(not features[feature],"Repeated Cargo game feature")
                features[feature] = true
            end
        end
        table.insert(args,arg)
    end
    if defaults then features.client,features.default = true,true end
    if not json_output then table.insert(args,"--message-format=json") end
    table.insert(args,"--no-run")
    local expected = {}
    for feature in pairs(features) do table.insert(expected,feature) end
    table.sort(expected)
    return args,table.concat(expected,",")
end

local function game_harness(ctx,stdout,expected_features)
    local json = import("core.base.json",{anonymous=true})
    local function absolute(value) return path.absolute(value,ctx.root) end
    local manifest,source = absolute("game/Cargo.toml"),absolute("game/main.rs")
    local selected,finished
    for line in stdout:gmatch("[^\r\n]+") do
        assert(not finished,"Output followed Cargo harness build terminal")
        local item = json.decode(line)
        if item.reason == "build-finished" then
            assert(item.success == true,"Cargo harness build did not succeed")
            finished = true
        elseif item.reason == "compiler-artifact" and item.manifest_path and
                absolute(item.manifest_path) == manifest and item.profile.test == true then
            local target,profile = item.target,item.profile
            assert(not selected and target.name == "wreckshop" and table.concat(target.kind,",") == "bin" and
                absolute(target.src_path) == source and type(item.executable) == "string" and
                profile.opt_level == "0" and profile.debug_assertions == true and profile.overflow_checks == true,
                "Unexpected Cargo game harness artifact")
            table.sort(item.features)
            assert(table.concat(item.features,",") == expected_features,"Unexpected Cargo game harness features")
            selected = absolute(item.executable)
            assert(path.is_absolute(item.executable) and #item.filenames == 1 and absolute(item.filenames[1]) == selected,
                "Cargo game harness filename differs from its executable")
        end
    end
    return assert(finished and selected,"Missing Cargo game harness artifact or terminal")
end

local function with_game_harness(ctx,e,private,argv,output,opt,command)
    local args,features = harness_build_arguments(argv)
    if not args then return command(opt) end
    local stdout_path = assert(opt.stdout,"Missing original Cargo stdout path")
    local stderr_path = assert(opt.stderr,"Missing original Cargo stderr path")
    local code
    local prepare = {
        stdout=stdout_path..".harness-prebuild",
        stderr=stderr_path..".harness-prebuild",
        envs=opt.envs,curdir=opt.curdir,timeout=opt.timeout,
        started=opt.started,expired=opt.expired,
        exited=function(exit) code = exit end,
    }
    -- A stop before the final command must leave the caller its output and exit code.
    -- A zero exit is never forwarded here: the tests have not run.
    local function report_stop()
        for _,pair in ipairs({{prepare.stdout,stdout_path},{prepare.stderr,stderr_path}}) do
            try {
                function() if os.isfile(pair[1]) and not os.exists(pair[2]) then os.cp(pair[1],pair[2]) end end,
                catch {function(reason) wprint("Cargo harness prebuild output copy failed: %s",tostring(reason)) end}
            }
        end
        if code and code ~= 0 and opt.exited then
            try {
                function() opt.exited(code) end,
                catch {function(reason) wprint("Cargo harness prebuild exit report failed: %s",tostring(reason)) end}
            }
        end
    end
    local file = stdout_path..".harness-prebuild-exit.json"
    assert(not os.exists(file) and not os.islink(file),"Cargo prebuild terminal already exists")
    local text,failure,record_error
    try {
        function() text = e.invoke(e,e.cargo,args,prepare) end,
        catch {function(reason) failure = tostring(reason) end}
    }
    try {
        function() e.files.write_record(file,{command=args,exit=code,failure=failure}) end,
        catch {function(reason) record_error = tostring(reason) end}
    }
    if failure then
        if record_error then wprint("Cargo harness prebuild terminal write failed: %s",record_error) end
        report_stop()
        raise("%s",failure)
    end
    local executable,dir,binding
    try {
        function()
            if record_error then raise("%s",record_error) end
            assert(not ctx.cancelled or not ctx.cancelled(),"Cancelled during Cargo harness prebuild")
            executable = game_harness(ctx,text,features)
            dir,binding = private.harness(ctx,e,argv,output,executable)
            assert(dir and binding,"Missing trusted exact Cargo harness binding")
        end,
        catch {function(reason) failure = tostring(reason) end}
    }
    if failure then
        report_stop()
        raise("%s",failure)
    end
    -- The prebuild already reported the start.
    local final = table.copy(opt)
    final.started = nil
    -- with_harness can fail before it runs the command: a held lock, a failed
    -- helper publication or a changed image. That is a stop too.
    local entered,output_text,error_text,case_assertion,case_exit
    if opt.native_case_assertion then
        final.exited = function(code)
            case_exit = code
            if opt.exited then opt.exited(code) end
        end
    end
    try {
        function()
            output_text,error_text = private.with_harness(ctx,e,dir,final,function(isolated)
                entered = true
                local stdout,stderr
                if opt.native_case_assertion then
                    local primary
                    try {function() stdout,stderr = command(isolated) end,
                         catch {function(reason) primary = tostring(reason) end}}
                    if primary then
                        if case_exit ~= 101 or (ctx.cancelled and ctx.cancelled()) or
                           not os.isfile(stdout_path) or os.islink(stdout_path) or
                           not os.isfile(stderr_path) or os.islink(stderr_path) then
                            raise("%s", primary)
                        end
                        stdout = io.readfile(stdout_path, {encoding="binary"}):gsub("\r\n", "\n")
                        stderr = io.readfile(stderr_path, {encoding="binary"})
                        local selected = opt.native_case_assertion.filter
                        -- A registered case must explicitly mark its body
                        -- assertion. Untyped panics, setup and cleanup failures
                        -- remain failures without retry authority.
                        if not stdout:find("\nrunning 1 test\n",1,true) or
                           not stdout:find("\ntest " .. selected .. " ... FAILED\n",1,true) or
                           not stdout:find("\n---- " .. selected .. " stdout ----\n",1,true) or
                           not stdout:match("panicked at [^\n]+\nWRECKSHOP_CASE_ASSERTION: [^\n]+\n") or
                           not stdout:match("\ntest result: FAILED%. 0 passed; 1 failed; 0 ignored; 0 measured; %d+ filtered out; finished in [%d%.]+s%s*$") then
                            raise("%s", primary)
                        end
                        case_assertion = primary
                    end
                else
                    stdout,stderr = command(isolated)
                end
                local seen
                for line in stderr:gmatch("[^\r\n]+") do
                    local file = line:match("^%s*Running .-%((.+)%)%s*$")
                    if file and path.filename(file):match("^wreckshop%-[0-9a-f]+%.exe$") then
                        assert(not seen and path.absolute(file,ctx.root) == executable,
                            "Cargo ran a different or duplicate game harness")
                        seen = true
                    end
                end
                assert(seen,"Cargo did not announce the exact game harness")
                return stdout,stderr
            end,binding)
        end,
        catch {function(reason) failure = tostring(reason) end}
    }
    if failure then
        if not entered then report_stop() end
        raise("%s",failure)
    end
    if case_assertion then
        assert(e.private_test and opt.case_assertion_settled, "Native assertion custody did not settle")
        opt.case_assertion_settled(executable,e.files.file_hash(executable))
        raise("%s",case_assertion)
    end
    return output_text,error_text
end

-- rustc records these two crate-local environment dependencies in dep-info.
-- Only the primary Windows product routes set them, after caller env validation.
local function product_fingerprints(e, argv)
    if e.host ~= "windows" or e.slot or (argv[1] ~= "build" and argv[1] ~= "run") then return {} end
    local game, worker
    local defaults, dev, features = true, true, {}
    for i, arg in ipairs(argv) do
        if arg == "--" then break end
        if arg == "--no-default-features" then defaults = false end
        if arg == "--release" or arg == "-r" then dev = false end
        local profile = arg == "--profile" and argv[i + 1] or arg:match("^%-%-profile=(.+)$")
        if profile and profile ~= "dev" then dev = false end
        if arg == "--all-features" then features["test-incompatible-client"] = true end
        local requested = (arg == "--features" or arg == "-F") and argv[i + 1]
            or arg:match("^%-%-features=(.+)$")
        if requested then
            for feature in requested:gmatch("[^,%s]+") do
                features[feature:gsub("^wreckshop/", "")] = true
            end
        end
        if arg == "--workspace" then
            game, worker = true, true
        elseif arg == "-p" or arg == "--package" then
            game = game or argv[i + 1] == "wreckshop"
            worker = worker or argv[i + 1] == "wreckshop-worker"
        elseif arg == "--package=wreckshop" then
            game = true
        elseif arg == "--package=wreckshop-worker" then
            worker = true
        end
    end
    local result = {}
    if game then
        local paths = {"Cargo.toml", "Cargo.lock", ".cargo", "game",
            "experiences/movement/experience.toml", "experiences/movement/shared/profile.toml",
            "experiences/movement/client/profile.toml", "experiences/movement/server/profile.toml"}
        -- steady_initial_start is compiled only by the ordinary Windows debug client.
        if dev and (defaults or features.client) and not features.server and
            not features["gameplay-trial"] and not features["test-incompatible-client"] then
            table.insert(paths, "tools/pipeline/domains/launch/native/src/steady_initial_protocol.rs")
        end
        -- These are the exact package definitions embedded by addon-host/sources.rs.
        for _, language in ipairs({"rust", "c", "cpp", "zig", "odin", "c3", "assemblyscript", "csharp", "luau"}) do
            local package = "addons/" .. language .. "/movement/"
            table.join2(paths, {package .. "addon.toml", package .. "client/profile.toml", package .. "server/profile.toml"})
        end
        local inputs = e.files.snapshot(e.root, paths)
        local shared_job = "game/runtime/addon-worker/src/job.rs"
        for key in pairs(inputs) do
            if key ~= shared_job and key:match("^game/runtime/addon%-worker/") then inputs[key] = nil end
        end
        result.WRECKSHOP_PRODUCT_GAME_INPUT_SHA256 = e.files.fingerprint(inputs)
    end
    if worker then
        local inputs = e.files.snapshot(e.root, {"Cargo.toml", "Cargo.lock", ".cargo",
            "game/runtime/addon-worker", "game/runtime/bindings"})
        result.WRECKSHOP_PRODUCT_WORKER_INPUT_SHA256 = e.files.fingerprint(inputs)
    end
    return result
end

function invoke(ctx,e,argv,opt)
    opt = opt or {}
    local worker_root = opt.envs and opt.envs.WRECKSHOP_WORKER_CHECK_ROOT
    if worker_root ~= nil then
        assert(ctx.name == "native-rust-worker-check" and (ctx.scope == "case" or ctx.scope == "suite") and
            argv[1] == "test" and not ctx.slot and not e.slot and type(worker_root) == "string" and
            path.is_absolute(worker_root) and worker_root == path.join(ctx.work_dir,"rust-worker-check","fixtures") and
            os.isdir(worker_root) and not os.islink(worker_root),"Invalid registered worker scratch")
    end
    local output,finish = arguments(e,argv,opt,worker_root)
    config(e)
    local dir = output
    while dir and e.root and #dir >= #e.root do
        assert(not os.islink(dir),"linked Cargo output path " .. dir)
        if path.directory(dir) == dir then break end
        dir = path.directory(dir)
    end
    assert(not ctx.cancelled or not ctx.cancelled(), "cancelled before Cargo")
    local install = import("tools.pipeline.domains.build.installation",{rootdir=ctx.root,anonymous=true})
    install.verify(e,false,{rust=true,zig=true})
    if argv[1] == "fetch" and ctx.inputs.Fetch == true and not ctx.offline then
        opt.envs = opt.envs or {}
        opt.envs.CARGO_NET_OFFLINE = "false"
    end
    local function command(opt)
        local fingerprints = product_fingerprints(e, argv)
        if fingerprints.WRECKSHOP_PRODUCT_GAME_INPUT_SHA256 or fingerprints.WRECKSHOP_PRODUCT_WORKER_INPUT_SHA256 then
            opt = table.copy(opt)
            opt.envs = table.copy(opt.envs or {})
            for key, value in pairs(fingerprints) do opt.envs[key] = value end
        end
        local stdout, stderr = e.invoke(e,e.cargo,argv,opt)
        assert(not ctx.cancelled or not ctx.cancelled(), "cancelled during Cargo")
        if fingerprints.WRECKSHOP_PRODUCT_GAME_INPUT_SHA256 or fingerprints.WRECKSHOP_PRODUCT_WORKER_INPUT_SHA256 then
            local current = product_fingerprints(e, argv)
            for key, value in pairs(fingerprints) do
                assert(current[key] == value, "Product package inputs changed during Cargo")
            end
        end
        return stdout, stderr
    end
    if argv[1] == "test" then
        local private = import("tools.pipeline.domains.build.private_files",{rootdir=ctx.root,anonymous=true})
        local dir = private.harness(ctx,e,argv,output)
        if dir then
            if e.host == "windows" and not e.slot then
                return with_game_harness(ctx,e,private,argv,output,opt,command)
            end
            return private.with_harness(ctx,e,dir,opt,command)
        end
    end
    if finish then
        local stdout,stderr,failure
        try {
            function() stdout,stderr = command(opt) end,
            catch {function(reason) failure = tostring(reason) end}
        }
        finish()
        if failure then raise("%s",failure) end
        return stdout,stderr
    end
    return command(opt)
end
