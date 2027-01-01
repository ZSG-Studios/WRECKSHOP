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

-- Use the existing normal server publication for both images. Its receipt
-- binds the adjacent worker and the server to the same current build inputs.
local function server_products(ctx,e)
    local home = path.join(e.output,"live","server")
    local server = path.join(home,"wreckshop" .. e.exe_suffix)
    local worker = path.join(home,"wreckshop-worker" .. e.exe_suffix)
    local server_hash = e.files.file_hash(server)
    local proof = module(ctx,"domains.build.private_files").role(ctx,e,server)
    assert(proof.worker and e.files.file_hash(server) == server_hash and
        e.files.file_hash(worker) == proof.worker,"Linux server publication changed")
    return server,worker,{server=server_hash,worker=proof.worker,buildReceipt=proof.receiptSha256}
end

local function verify_products(ctx,e,expected)
    local _,_,actual = server_products(ctx,e)
    assert(actual.server == expected.server and actual.worker == expected.worker and
        actual.buildReceipt == expected.buildReceipt,"Linux build receipt or image changed")
end

local function execute(ctx,e,id,spec,work)
    assert(spec.schema == 1 and spec.id == id,"wrong Linux CPU contract")
    if id == "role-graph" then
        assert(spec.source == "tools/pipeline/domains/launch/graph.lua" and spec.control == "bevy_render","wrong client control")
        return graph(ctx,e,work)
    elseif id == "check-rust-worker" then
        assert(spec.profile == "direct" and spec.seconds == 600 and spec.source == "addons/rust/movement/shared/src/bridge.rs","wrong Rust control")
        local _,worker,inputs = server_products(ctx,e)
        local wasm = path.join(work,"movement-rust.wasm")
        module(ctx,"domains.build.installation").verify(e,false,{rust=true})
        e.invoke(e,e.rustc,{"--target","wasm32-unknown-unknown","--crate-type","cdylib","--edition","2021",
            "-C","linker="..e.lld,"-C","opt-level=3","-C","panic=abort","-C","strip=symbols",
            "-C","link-arg=--no-entry","-C","link-arg=--export-memory","-C","link-arg=-z",
            "-C","link-arg=stack-size=4096","-C","link-arg=--initial-memory=65536","-C","link-arg=--max-memory=65536",
            path.join(ctx.root,spec.source),"-o",wasm})
        local digest = e.files.file_hash(wasm)
        verify_products(ctx,e,inputs)
        inputs.module = digest
        e.files.write_record(path.join(work,"inputs.json"),inputs)
        local output,err = e.invoke(e,worker,{"--check-addon","direct",wasm},{timeout=600000,stdout=path.join(work,"test.log")})
        module(ctx,"domains.build.guests").verdict(ctx,output,err)
        verify_products(ctx,e,inputs)
        assert(digest == e.files.file_hash(wasm),"Linux worker module changed")
        if ctx.command == id then e.files.publish(wasm,path.join(e.data,"target/guests/movement-rust.wasm"),digest) end
    elseif id == "startup-blank" then
        assert(spec.experience == "blank" and spec.seconds == 60 and spec.source == "experiences/blank/tests/expected/startup.txt","wrong blank fixture")
        assert(not os.exists(path.join(ctx.root,"experiences/sandbox")),"blank startup requires absent Sandbox")
        local server,_,inputs = server_products(ctx,e)
        e.files.write_record(path.join(work,"inputs.json"),inputs)
        local expected = io.readfile(path.join(ctx.root,spec.source)):gsub("\r\n","\n"):gsub("\n$","") .. "\n"
        local output,err = e.invoke(e,server,{"--startup",ctx.root,"blank"},{timeout=60000,stdout=path.join(work,"startup.log")})
        verify_products(ctx,e,inputs)
        assert(output == expected and err == "","blank startup output changed")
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
        if row.id == "role-graph" then return execute(current,e,row.id,spec,work) end
        return e.files.exclusive(path.join(e.data,"locks/native-products.lock"),function()
            return execute(current,e,row.id,spec,work)
        end)
    end)
end
