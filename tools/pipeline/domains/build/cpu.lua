local function module(ctx,name)
    return import("tools.pipeline." .. name,{rootdir=ctx.root,anonymous=true})
end

local function lines(text)
    local list = {}
    for line in text:gmatch("[^\r\n]+") do table.insert(list,line) end
    return list
end

function graph(ctx,e,work)
    local graph = module(ctx,"domains.launch.graph")
    local cargo = module(ctx,"domains.build.cargo")
    local streams = {}
    for _,role in ipairs({"server","client"}) do
        local args = table.join(graph.cargo_arguments(role,e.target_triple,true),{"--color","never"})
        local result = cargo.invoke(ctx,e,args,{stdout=path.join(work,role .. ".txt")})
        streams[role] = lines(result)
    end
    local result = graph.analyze(ctx.root,streams.server,streams.client)
    e.files.write_record(path.join(work,"graph.json"),{target=e.target_triple,server=streams.server,
        clientControlGraph=streams.client,clientControl=result.client_control,typeOnly=result.type_only})
    return true
end

local function execute(ctx,e,id,spec,work)
    assert(spec.schema == 1 and spec.id == id,"wrong Linux CPU contract")
    local dir = path.join(e.output,e.target_triple,"debug")
    if id == "role-graph" then
        assert(spec.source == "tools/pipeline/domains/launch/graph.lua" and spec.control == "bevy_render","wrong client control")
        return graph(ctx,e,work)
    elseif id == "check-rust-worker" then
        assert(spec.profile == "direct" and spec.seconds == 600 and spec.source == "addons/rust/movement/shared/src/bridge.rs","wrong Rust control")
        local worker = path.join(dir,"wreckshop-worker" .. e.exe_suffix)
        local before = e.files.file_hash(worker)
        local wasm = path.join(work,"movement-rust.wasm")
        module(ctx,"domains.build.installation").verify(e,false,{rust=true})
        e.invoke(e,e.rustc,{"--target","wasm32-unknown-unknown","--crate-type","cdylib","--edition","2021",
            "-C","linker="..e.lld,"-C","opt-level=3","-C","panic=abort","-C","strip=symbols",
            "-C","link-arg=--no-entry","-C","link-arg=--export-memory","-C","link-arg=-z",
            "-C","link-arg=stack-size=4096","-C","link-arg=--initial-memory=65536","-C","link-arg=--max-memory=65536",
            path.join(ctx.root,spec.source),"-o",wasm})
        local digest = e.files.file_hash(wasm)
        local output,err = e.invoke(e,worker,{"--check-addon","direct",wasm},{timeout=600000,stdout=path.join(work,"test.log")})
        module(ctx,"domains.build.guests").verdict(ctx,output,err)
        assert(before == e.files.file_hash(worker) and digest == e.files.file_hash(wasm),"Linux worker or module changed")
        if ctx.command == id then e.files.publish(wasm,path.join(e.data,"target/guests/movement-rust.wasm"),digest) end
        e.files.write_record(path.join(work,"inputs.json"),{worker=before,module=digest})
    elseif id == "startup-blank" then
        assert(spec.experience == "blank" and spec.seconds == 60 and spec.source == "experiences/blank/tests/expected/startup.txt","wrong blank fixture")
        assert(not os.exists(path.join(ctx.root,"experiences/sandbox")),"blank startup requires absent Sandbox")
        local server = path.join(dir,"wreckshop" .. e.exe_suffix)
        local before = e.files.file_hash(server)
        local expected = io.readfile(path.join(ctx.root,spec.source)):gsub("\r\n","\n"):gsub("\n$","") .. "\n"
        local output,err = e.invoke(e,server,{"--startup",ctx.root,"blank"},{timeout=60000,stdout=path.join(work,"startup.log")})
        assert(output == expected and err == "" and before == e.files.file_hash(server),"blank startup output or binary changed")
    else raise("Unknown CPU case %s",id) end
    return true
end

function verify(ctx)
    local expected = {["role-graph"]=true,["check-rust-worker"]=true,["startup-blank"]=true}
    assert(ctx.host == "linux" and ctx.offline and (ctx.scope == "case" or #ctx.cases == 3),"requires native offline Linux x64")
    local e
    return module(ctx,"domains.build.suite").run(ctx,function(current,row,spec,work)
        assert(expected[row.id],"unexpected CPU selector")
        e = e or module(ctx,"core.build").env(ctx)
        return execute(current,e,row.id,spec,work)
    end)
end
