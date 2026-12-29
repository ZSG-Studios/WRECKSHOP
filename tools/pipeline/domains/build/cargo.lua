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

function arguments(e,argv,options)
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

function invoke(ctx,e,argv,opt)
    opt = opt or {}
    local output,finish = arguments(e,argv,opt)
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
        local stdout, stderr = e.invoke(e,e.cargo,argv,opt)
        assert(not ctx.cancelled or not ctx.cancelled(), "cancelled during Cargo")
        return stdout, stderr
    end
    if argv[1] == "test" then
        local private = import("tools.pipeline.domains.build.private_files",{rootdir=ctx.root,anonymous=true})
        local dir = private.harness(ctx,e,argv,output)
        if dir then return private.with_harness(ctx,e,dir,opt,command) end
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
