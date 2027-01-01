-- Drives the production trial batch with synthetic Cargo output and files.
-- Nothing is built or started. Both harness layouts and the helper refusals.
function check(ctx,row,spec,work)
    assert(row.id=="trial-helper-layouts" and spec.id==row.id and spec.kind==row.id,"wrong trial helper case")
    local opt={rootdir=ctx.root,anonymous=true}
    local data=import("tools.pipeline.core.data",opt)
    local json=import("core.base.json",{anonymous=true})
    local pcall=import("lib.lua.pcall",{anonymous=true})
    local launch=path.join(ctx.root,"tools/pipeline/domains/launch")
    local unit,other="0123456789abcdef","fedcba9876543210"

    local function put(file,text)
        os.mkdir(path.directory(file))
        io.writefile(file,text,{encoding="binary"})
    end

    -- The copies keep every production line. The launch folder stays the
    -- original one, and the long role target is shortened to fit Windows paths.
    local function load(name,source,prelude,extra)
        local text=io.readfile(source)
        text=text:gsub("os%.scriptdir%(%)",function() return string.format("%q",launch) end)
        text=text:gsub("live/gameplay%-trial/targets","t")
        io.writefile(path.join(work,name..".lua"),(prelude or "")..text..(extra or ""))
        return import(name,{rootdir=work,anonymous=true,nocache=true})
    end

    -- A copy asks for some modules by name. These answer from a table it is given.
    local prelude=[[
local original_import=import
local fakes={}
function set_fakes(value) for name,module in pairs(value) do fakes[name]=module end end
local function import(name,options)
    return fakes[name] or original_import(name,options)
end
]]

    local function run(label,layout,mutate)
        local base=path.join(work,label)
        local root=path.join(base,"r")
        local target=path.join(root,".data/build/t/c")
        local deps=path.join(target,"debug/deps")
        local out=path.join(target,"debug/build/wreckshop",unit,"out")
        os.mkdir(deps)
        os.mkdir(out)
        local folder=layout=="deps" and deps or out
        local image=path.join(folder,"wreckshop-"..unit..".exe")
        put(image,"harness "..label)
        for _,name in ipairs({"game/main.rs","game/Cargo.toml","rustc.exe","linker.exe",
                "tools/pipeline/domains/daybreak/native/Cargo.toml",
                "tools/pipeline/domains/daybreak/native/Cargo.lock",
                "tools/pipeline/domains/daybreak/native/src/main.rs"}) do
            put(path.join(root,name),name)
        end
        put(path.join(base,"built","wreckshop-private-files.exe"),"helper of unit "..unit)

        local env={host="windows",exe_suffix=".exe",target_triple="x86_64-pc-windows-gnullvm",
            data=path.join(root,".data"),temp=path.join(base,"temp"),
            rustc=path.join(root,"rustc.exe"),linker=path.join(root,"linker.exe")}
        env.files={
            file_hash=function(file) return hash.sha256(file):upper() end,
            snapshot=function()
                local map={}
                for _,name in ipairs({"Cargo.toml","Cargo.lock","src/main.rs"}) do
                    map["tools/pipeline/domains/daybreak/native/"..name]=name
                end
                return map
            end,
            fingerprint=function() return "synthetic" end,
            digest=function() return "synthetic" end,
            exclusive=function(_,action) return action() end,
            publish_set=function(items) for _,item in ipairs(items) do os.cp(item.source,item.destination) end end,
            write_record=function(file,value) data.write(file,value) end}

        -- Only the helper compile is replaced. Placement and checks are real.
        local private=load("private_fixture_"..label,
            path.join(ctx.root,"tools/pipeline/domains/build/private_files.lua"),nil,[[

function prepare(ctx,e)
    local source=path.join(path.directory(e.temp),"built","wreckshop-private-files"..e.exe_suffix)
    return {source=source,receipt=identity(ctx,e,source)}
end
]])
        local receipt=load("receipt_fixture_"..label,path.join(launch,"trial_rust_receipt.lua"),prelude)
        receipt.set_fakes({["tools.pipeline.backends.windows.launch"]=
            import("tools.pipeline.backends.windows.launch",opt)})

        local process={}
        function process.environment() return env end
        function process.run(_,request)
            os.mkdir(request.dir)
            if request.argv[1]=="cargo" then
                local artifact={reason="compiler-artifact",profile={test=true},executable=path.normalize(image),
                    target={name="wreckshop",kind={"bin"},src_path=path.join(root,"game/main.rs")},
                    manifest_path=path.join(root,"game/Cargo.toml"),features={"client","gameplay-trial"}}
                local text=json.encode(artifact).."\n"..json.encode({reason="build-finished",success=true}).."\n"
                put(path.join(request.dir,"stdout.log"),text)
                put(path.join(request.dir,"stderr.log"),"")
                return {code=0,timed_out=false,stdout=text}
            end
            local helper=path.join(folder,"wreckshop-private-files.exe")
            assert(os.isfile(helper),"helper was not placed beside the harness")
            if mutate then mutate(helper,path.join(target,"debug/build/wreckshop",other,"out")) end
            request.verify()
            return {code=0,timed_out=false,stdout="running 1 test\ntest a::b ... ok\n\n"..
                "test result: ok. 1 passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.00s\n"}
        end

        local module=load("trial_fixture_"..label,path.join(launch,"trial_rust.lua"),prelude,
            "\nfunction fixture(...) return batch_run(...) end\n")
        module.set_fakes({
            ["tools.pipeline.domains.launch.process"]=process,
            ["tools.pipeline.domains.build.private_files"]=private,
            ["tools.pipeline.domains.launch.trial_rust_receipt"]=receipt,
            ["tools.pipeline.core.platform"]={resolve=function() return {can_execute=true,host="windows"} end},
            ["tools.pipeline.backends.windows.launch"]={trial_rust=function() return true end}})

        local entry={id="synthetic",file="synthetic",source="synthetic",test="a::b"}
        local batch={role="c",features="client,gameplay-trial",cases={entry},by_name={["a::b"]=entry}}
        local fixture_ctx={name="launch-trial-rust",scope="case",root=root,host="windows",
            work_dir=path.join(root,".data/w"),cancelled=function() return false end}
        os.mkdir(fixture_ctx.work_dir)
        local ok,result=pcall(module.fixture,fixture_ctx,data,batch)
        local verified=os.isfile(path.join(fixture_ctx.work_dir,"batch-c","verified.json"))
        return ok,result,verified,folder
    end

    for _,layout in ipairs({"deps","out"}) do
        local ok,result,verified,folder=run(layout,layout,nil)
        assert(ok and verified,layout.." layout was refused: "..tostring(result))
        assert(path.directory(result.image)==path.normalize(folder) and
            os.isfile(path.join(folder,"wreckshop-private-files.exe")),layout.." helper is not beside the harness")
    end

    -- moved: only another unit holds a helper. swapped: another unit's helper
    -- bytes sit beside the harness. missing: there is no helper.
    local refusals={
        {"moved","Missing original trial harness sibling",function(helper,foreign)
            os.mkdir(foreign)
            os.mv(helper,path.join(foreign,path.filename(helper)))
        end},
        {"swapped","private-files receipt mismatch for sha256",function(helper)
            io.writefile(helper,"helper of unit "..other,{encoding="binary"})
        end},
        {"missing","Missing original trial harness sibling",function(helper) os.rm(helper) end}}
    for _,case in ipairs(refusals) do
        local ok,reason,verified=run(case[1],"out",case[3])
        assert(not ok and tostring(reason):find(case[2],1,true),case[1].." helper: "..tostring(reason))
        assert(not verified,case[1].." helper still wrote a verified record")
    end
    return {result="pass",layouts=2,refusals=#refusals}
end
