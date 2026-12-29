local function program(e,folder,name)
    return path.join(folder,"debug",name .. e.exe_suffix)
end

function run(ctx,e)
    local cargo = import("tools.pipeline.domains.build.cargo",{rootdir=ctx.root,anonymous=true})
    local function build(package,dir,features,trial)
        local args = {"build","--locked","--offline","-p",package,"--target-dir",dir}
        if e.explicit_target then table.join2(args,{"--target",e.target_triple}) end
        if trial then table.join2(args,{"--profile","dev","--bin","wreckshop"}) end
        if features then table.join2(args,{"--no-default-features","--features",features}) end
        cargo.invoke(ctx,e,args)
        local source = program(e,e.explicit_target and path.join(dir,e.target_triple) or dir,package)
        assert(os.isfile(source) and os.filesize(source)>0,"missing role image " .. source)
        return source,e.files.file_hash(source)
    end
    local function execute()
        if ctx.command == "prepare-csharp" then
            build("wreckshop-worker",e.output)
            build("wreckshop-dotnet-pack",e.output)
            return true
        end
        local trial = ctx.command:match("^build%-trial%-(.+)$")
        local role = trial or ctx.command:sub(7)
        if role == "worker" then
            local file,digest = build("wreckshop-worker",e.output)
            return {program=file,sha256=digest}
        end
        assert(role == "client" or role == "server" or role == "incompatible-client","unknown role")
        local private = import("tools.pipeline.domains.build.private_files",{rootdir=ctx.root,anonymous=true})
        local inputs = private.role_inputs(ctx,e)
        local live = path.join(e.output,"live")
        local directory = trial and path.join(live,"gameplay-trial") or live
        local server = role == "server"
        local incompatible = role == "incompatible-client"
        local names = server and "server" or "client"
        local client = path.join(directory,"client","wreckshop" .. e.exe_suffix)
        local worker,worker_hash
        local prior
        if incompatible then prior = e.files.file_hash(client) end
        if server then
            if trial then
                worker = path.join(live,"server","wreckshop-worker" .. e.exe_suffix)
                local prior_server = private.role(ctx,e,path.join(live,"server","wreckshop"..e.exe_suffix))
                worker_hash = assert(prior_server.worker,"missing trial worker provenance")
                assert(worker_hash == e.files.file_hash(worker),"reused worker differs from server package")
            else
                worker,worker_hash = build("wreckshop-worker",e.output)
                build("wreckshop-dotnet-pack",e.output)
            end
        end
        local features = incompatible and "test-incompatible-client" or server and "server" or nil
        if trial then features = (features or "client") .. ",gameplay-trial" end
        local target = trial and path.join(directory,"targets",role) or
            (e.explicit_target and server and e.output or path.join(live,role .. "-target"))
        local source,digest = build("wreckshop",target,features,trial)
        if incompatible then assert(prior == e.files.file_hash(client) and digest ~= prior, "incompatible role did not remain distinct") end
        local destination = path.join(directory,names,(incompatible and "wreckshop-client-incompatible" or "wreckshop") .. e.exe_suffix)
        local helper = private.prepare(ctx,e)
        if incompatible then private.role(ctx,e,client,helper.receipt.sha256) end
        local sibling = private.product(helper,path.directory(destination))
        local products = {{source=source,destination=destination,sha256=digest}}
        if not incompatible then table.insert(products,sibling) end
        if server then
            table.insert(products,{source=worker,destination=path.join(directory,"server","wreckshop-worker" .. e.exe_suffix),sha256=worker_hash})
        end
        assert(inputs == private.role_inputs(ctx,e),"role inputs changed during compilation")
        local proof = {role=role,trial=trial ~= nil,target=e.target_triple,features=features or "default",inputsSha256=inputs,
                       program=digest,worker=worker_hash,privateHelper=helper.receipt}
        local pending = path.join(e.temp,"role.build.json")
        e.files.write_record(pending,proof)
        table.insert(products,{source=pending,destination=destination..".build.json",sha256=e.files.file_hash(pending)})
        assert(not ctx.cancelled or not ctx.cancelled(), "cancelled before role publication")
        e.files.publish_set(products,e.temp,function ()
            private.role(ctx,e,destination,helper.receipt.sha256)
        end)
        print("%s  %s",digest,destination)
        return proof
    end
    return e.files.exclusive(path.join(e.data,"locks/native-products.lock"),execute)
end
