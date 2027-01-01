-- A layout claim may examine one active case at a time. Mutations between
-- metadata invocations are the negative controls, never Cargo's side effects.
-- Each copy sits beside the case folders under a short name: a slot is deep and game/ holds long names.
local copied = {
    ["positive-control"]="m1", ["extra-member-undeclared"]="m2", ["extra-member-declared"]="m3",
    ["missing-member"]="m4", ["member-single-quoted"]="m5", ["member-path-dependency"]="m6",
    ["member-renamed"]="m7"
}

function case_source(work,id)
    return path.join(path.directory(work),assert(copied[id],"unexpected metadata case"),"src")
end

local function below(dir,root)
    local rel = path.relative(dir,root):gsub("\\","/")
    assert(not path.is_absolute(rel) and not rel:find("..",1,true),"metadata path leaves active case")
    local current = root
    assert(os.isdir(current) and not os.islink(current),"invalid metadata root")
    for part in rel:gmatch("[^/]+") do
        current = path.join(current,part)
        assert(not os.islink(current),"linked metadata path")
    end
end

local function inputs(e,dir)
    if dir == e.root then
        return e.files.fingerprint(e.files.snapshot(dir,{"Cargo.toml","Cargo.lock",".cargo","game","tools/addons/dotnet/pack"}))
    end
    local values = {}
    for _,relative in ipairs(e.files.entries(dir)) do
        if not relative:match("^%.data/") then
            values[relative] = e.files.file_hash(path.join(dir,relative))
        end
    end
    assert(values["Cargo.toml"] and values["Cargo.lock"],"missing copied workspace inputs")
    return e.files.fingerprint(values)
end

function bind(ctx,run)
    assert(ctx.command == "layout" and ctx.scope == "suite" and (ctx.name == "layout" or ctx.name == "discovery")
        and ctx.work_dir == path.join(ctx.data_root,"testing/workspace/discovery",run,ctx.name),
        "unexpected layout claim")
    local registry = import("tools.pipeline.core.registry",{rootdir=ctx.root,anonymous=true})
    local cases,index = registry.copy(ctx.cases),1
    local previous = ctx.on_case
    local driver = table.copy(ctx.slot_driver)
    ctx.slot_driver = driver
    -- Resolve the immutable manifest separately from the writable case root.
    -- This runs before the metadata reader is allowed to create a Cargo home.
    driver.metadata_directory = function(dir)
        local row = assert(cases[index],"inactive layout case")
        assert(not ctx.cancelled() and ctx.run_id == run,"inactive metadata claim")
        local real = ctx.name == "layout" and row.id == "checkout-inventory"
        if not dir then
            assert(not real,"checkout-inventory requires core.build.metadata_env(request, dir) before creating Cargo paths")
            return
        end
        assert(real or (ctx.name == "discovery" and copied[row.id]),"unexpected metadata case")
        local work = path.join(ctx.work_dir,row.id)
        assert(dir == (real and ctx.root or case_source(work,row.id)),"wrong metadata source")
        local outputs = real and work or dir
        below(outputs,ctx.data_root)
        assert(os.isdir(outputs),"missing case workspace")
        return outputs
    end
    ctx.on_case = function(record)
        local row = cases[index]
        assert(row and not ctx.cancelled() and record.suite == ctx.name and record.run == run and record.result == "pass"
            and record.id == row.id and record.file == row.file,"out-of-order layout evidence")
        index = index+1
        if previous then previous(record) end
    end
    driver.metadata = function(e,argv,options)
        local row = assert(cases[index],"inactive layout case")
        local live = index
        local real = ctx.name == "layout" and row.id == "checkout-inventory"
        assert(real or (ctx.name == "discovery" and copied[row.id]),"case cannot inspect a Cargo workspace")
        local work = path.join(ctx.work_dir,row.id)
        local dir = real and ctx.root or case_source(work,row.id)
        local manifest = path.join(dir,"Cargo.toml")
        local command = {"metadata","--no-deps","--offline","--format-version","1","--manifest-path",manifest}
        assert(#argv == #command and options.envs,"invalid selected metadata request")
        for i,arg in ipairs(command) do assert(argv[i] == arg,"selected metadata arguments changed") end
        for key in pairs(options.envs) do assert(key == "CARGO_TARGET_DIR","unexpected metadata environment") end
        local target = options.envs.CARGO_TARGET_DIR
        local function check()
            assert(index == live and not ctx.cancelled() and ctx.run_id == run and e.root == ctx.root and e.slot == ctx.slot and
                ctx.job == e.envs.WRECKSHOP_VALIDATION_JOB and e.data == ctx.data_root and e.command == "layout" and
                e.envs.CARGO_NET_OFFLINE == "true" and e.envs.CARGO_HOME == e.cargo_home,
                "inactive layout metadata claim")
            below(work,e.data)
            assert(os.isdir(work),"missing selected case workspace")
            if not real then below(dir,ctx.work_dir) end
            local outputs = driver.metadata_directory(dir)
            assert(e.cargo_home == path.join(outputs,".data/cargo") and target == path.join(outputs,".data/target"),
                   "metadata must use the active case's private Cargo paths")
            below(target,outputs)
            below(e.cargo_home,outputs)
            return inputs(e,dir)
        end
        local before = check()
        return manifest,function() assert(check() == before,"Cargo altered selected metadata inputs") end
    end
    return function()
        driver.metadata,driver.metadata_directory = nil,nil
        assert(index == #cases+1 and not ctx.cancelled(),"missing selected layout case evidence")
    end
end
