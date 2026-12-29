-- An active ws-slot may only consume its own recorded SDKs. Do not enter the
-- primary native test adapter to acquire compilers, caches, or log paths.
local programs = {
    rustc={"rust","bin/rustc"},clang={"wasi","bin/clang"},["clang++"]={"wasi","bin/clang++"},
    zig={"zig","zig"},odin={"odin","odin"},c3c={"c3","c3c"},node={"node","node"},
    dotnet={"dotnet","dotnet"},["luau-compile"]={"luauc","luau-compile"}
}

function bind(ctx,e)
    local data = import("tools.pipeline.core.data",{rootdir=ctx.root,anonymous=true})
    local install = import("tools.pipeline.domains.build.installation",{rootdir=ctx.root,anonymous=true})
    local api = {read_json=data.read,write_json=data.write,sha256=e.files.file_hash,digest=e.files.digest}
    local function inside(location)
        local relative = path.relative(location,e.data):gsub("\\","/")
        assert(not path.is_absolute(relative) and relative ~= ".." and relative:sub(1,3) ~= "../","SDK path outside slot")
        return location
    end
    function api.build_env(task)
        assert(task == ctx and ctx.slot and ctx.slot == e.slot and ctx.data_root == e.data and
            ctx.slot_driver.isolated == true and ctx.slot_driver.task == "ws-slot" and
            os.getenv("WRECKSHOP_VALIDATION_DATA") == e.data and ctx.job == os.getenv("WRECKSHOP_VALIDATION_JOB")
            and ctx.offline and not ctx.cancelled(),"inactive SDK slot")
        inside(ctx.work_dir)
        return e
    end
    function api.host(task)
        api.build_env(task)
        local platform = import("tools.pipeline.core.platform",{rootdir=ctx.root,anonymous=true})
        local host = platform.resolve(task.root,task.host,task.target,task.host_arch,task.target_arch)
        assert(host.can_execute and task.name == "build-addons" and task.scope == "case","unexpected slot SDK consumer")
        return host
    end
    function api.snapshot(task,paths)
        api.host(task)
        return e.files.fingerprint(e.files.snapshot(task.root,paths))
    end
    function api.tool(task,key)
        api.build_env(task)
        if not task.backlog_tools[key] then
            local root = inside(key == "rust" and e.rust or assert(e.paths[key],"unregistered slot SDK"))
            install.verify(e,false,{[key]=true})
            task.backlog_tools[key] = root
        end
        return task.backlog_tools[key]
    end
    function api.program(task,name)
        local spec = assert(programs[name],"unexpected slot compiler")
        return path.join(api.tool(task,spec[1]),spec[2]..e.exe_suffix)
    end
    function api.checked(task,name,args,label,opt)
        api.host(task)
        local managed = path.join(task.work_dir,"managed")
        local pack = name == "cargo"
        local program
        if pack then
            local prefix = {"run","--locked","--offline","--frozen","--manifest-path",path.join(ctx.root,"Cargo.toml"),
                            "--package","wreckshop-dotnet-pack","--"}
            for i,word in ipairs(prefix) do assert(args[i] == word,"unexpected managed packer command") end
            local action = args[#prefix+1]
            assert(({image=true,["check-image"]=true,bundle=true,["check-bundle"]=true})[action] and
                opt and opt.cwd == ctx.root and path.directory(args[#prefix+2]) == managed,
                "unexpected managed packer operation")
            if action == "image" then assert(path.directory(args[#prefix+5]) == managed,"wrong managed image path") end
            api.tool(task,"rust")
            program = inside(e.cargo)
        else
            assert(opt and (opt.cwd == task.work_dir or opt.cwd == managed),"unexpected slot compilation directory")
            inside(opt.cwd)
            program = api.program(task,name)
        end
        local digest = e.files.file_hash(program)
        assert(label:match("^[%w_%-]+$") or label:match("^managed%-%x+%-[%w_%-]+%.c$"),"unexpected slot compilation label")
        local logs = path.join(task.work_dir,"native-logs",label)
        assert(not os.exists(logs),"existing compiler evidence")
        e.files.directory(logs)
        data.write(path.join(logs,"command.json"),{program=path.filename(program),executable_sha256=digest,
            argv_sha256=e.files.digest(table.concat(args,"\0"))})
        local options = {curdir=opt.cwd,stdout=path.join(logs,"stdout.log"),
            stderr=path.join(logs,"stderr.log"),started=function()
                data.write(path.join(logs,"started.json"),{started=true,start_time=os.time()})
            end,exited=function(code)
                data.write(path.join(logs,"exit.json"),{started=true,exit_code=code,finished=os.time()})
            end}
        local out,err
        if pack then
            local cargo = import("tools.pipeline.domains.build.cargo",{rootdir=ctx.root,anonymous=true})
            out,err = cargo.invoke(task,e,args,options)
        else
            out,err = e.invoke(e,program,args,options)
        end
        assert(not ctx.cancelled() and digest == e.files.file_hash(program),"slot compiler changed")
        return out,err
    end
    return api
end
