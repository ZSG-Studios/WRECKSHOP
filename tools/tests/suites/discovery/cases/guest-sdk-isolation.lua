-- Exercise the task context used by each real fixture compile. These inert
-- markers model lookup order, never claim an installed SDK or execute it.
function check(ctx,row)
    local guests = import("domains.backlog.guests",{rootdir=path.join(ctx.root,"tools/pipeline"),anonymous=true})
    assert(row.id == "guest-sdk-isolation" and not ctx.cancelled())
    local shared = {root=ctx.root,name="native-guests",scope="suite",work_dir=ctx.work_dir,
                    inputs=ctx.inputs,offline=true,cancelled=ctx.cancelled,
                    backlog_tools={prior="recorded by parent"},backlog_producers={parent="prior compiler"}}
    local environment = {data=path.join(ctx.work_dir,"data"),envs={PATH="owned PATH",DOTNET_ROOT="configured root"}}
    shared.backlog_env = environment
    local cases = {
        {id="c",driver="clang",records={"wasi"},language={"-std=c17"}},
        {id="cpp",driver="clang++",records={"wasi"},language={"-std=c++23","-fno-exceptions","-fno-rtti"}},
        {driver="node",records={"binaryen","long","asc","node"}},
        {driver="dotnet",records={"monowasi","dotnet","wasi","monosdk","monotargets"}},
        {driver="clang++",records={"luau","wasi"}}
    }
    local compiler = import("domains.backlog.guest_compile",{rootdir=path.join(ctx.root,"tools/pipeline"),anonymous=true})
    local src = path.join(ctx.work_dir,"movement","shared","src")
    local output = path.join(ctx.work_dir,"addon.wasm")
    local previous
    for _,case in ipairs(cases) do
        if case.id then
            local driver,args = compiler.c_family_command(case.id,src,output)
            local expected = table.join(case.language,{
                "--target=wasm32-wasip1","-O3","-ffreestanding","-nostdlib",
                "-Wl,--no-entry,--strip-all,--export-memory,--export=wreck_buffer,--export=wreck_exchange",
                "-Wl,--no-stack-first,--global-base=1024,-z,stack-size=4096,--initial-memory=65536,--max-memory=65536",
                path.join(src,"bridge." .. case.id),"-o",output
            })
            assert(driver == case.driver and #args == #expected,"Unexpected guest compiler or argv length")
            for index,argument in ipairs(expected) do
                assert(args[index] == argument,case.id .. " guest argv changed at " .. index)
            end
        end
        local proofs = {}
        local task = guests.compile_context(shared,environment,proofs)
        assert(task.work_dir == shared.work_dir and task.name == shared.name and task.scope == shared.scope and
               task.root == shared.root and task.offline == true and task.cancelled == shared.cancelled and
               task.backlog_env.data == environment.data and task.backlog_env.envs.PATH == "owned PATH" and
               task.backlog_env.envs.DOTNET_ROOT == "configured root","Guest compile environment changed")
        assert(task.backlog_producers == proofs and table.empty(task.backlog_tools) and
               (not previous or task.backlog_tools ~= previous),"Guest inherited SDK or producer records")
        for _,key in ipairs(case.records) do task.backlog_tools[key] = key end
        proofs[case.driver] = "case compiler"
        task.backlog_env.envs.DOTNET_ROOT = "case " .. case.driver
        assert(shared.backlog_env == environment and environment.envs.DOTNET_ROOT == "configured root" and
               shared.backlog_tools.prior == "recorded by parent" and shared.backlog_tools.wasi == nil and
               shared.backlog_producers.parent == "prior compiler" and
               shared.backlog_producers[case.driver] == nil,"Guest changed parent compile evidence")
        previous = task.backlog_tools
    end
    return true
end
