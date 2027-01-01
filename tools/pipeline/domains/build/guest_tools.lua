local toolsets = {
    rust={"rust"}, c={"wasi"}, cpp={"wasi"}, zig={"zig"}, odin={"odin"}, c3={"c3"},
    assemblyscript={"node","asc","binaryen","long"}, luau={"wasi","luau","luauc"},
    csharp={"rust","dotnet","monowasi","monosdk","monotargets","wasi"}
}

-- dotnet resolves the process and project ancestors before running a
-- compiler. Cache hits skip managed.build, so check those roots here too.
function managed_selection(task)
    local src = path.join(task.root,"addons/csharp/movement/shared/src")
    local seen = {}
    local dirs = {task.root,src,path.join(src,"Gameplay"),path.join(task.root,"sdk/languages/csharp"),
                  path.join(task.root,"tools/pipeline/domains/backlog"),path.join(task.root,"tools/addons/dotnet")}
    if task.work_dir then table.insert(dirs,path.join(task.work_dir,"managed/bindings")) end
    for _,dir in ipairs(dirs) do
        local current = dir
        assert(path.is_absolute(current),"expected absolute managed input")
        while current and path.is_absolute(current) and not seen[current] do
            seen[current] = true
            local file = path.join(current,"global.json")
            assert(not os.exists(file) and not os.islink(file),"External SDK selection " .. file)
            current = path.directory(current)
        end
    end
end

function records(task,tools,id)
    if id == "csharp" then managed_selection(task) end
    local markers = {}
    for _,key in ipairs(assert(toolsets[id],"unknown guest "..id)) do
        local root = tools.tool(task,key)
        markers[key] = tools.sha256(path.join(root,".record"))
    end
    return markers
end

function versions(task,tools,id,entry)
    local e = tools.build_env(task)
    local function version(program,args)
        local out,err = e.invoke(e,program,args)
        return (out .. "\n" .. err):match("[^\r\n]+") or "missing: no tool version"
    end
    local function compiler(name,args)
        return version(tools.program(task,name),args or {"--version"})
    end
    local function wasi()
        return version(path.join(tools.tool(task,"wasi"),"bin","wasm-ld"..e.exe_suffix),{"--version"})
    end
    local build = entry.build
    local requires = true
    if id == "rust" then
        build.compiler = compiler("rustc")
        build.linker = version(e.lld,{"-flavor","wasm","--version"})
    elseif id == "c" or id == "cpp" or id == "luau" then
        build.compiler,build.linker = compiler(id == "c" and "clang" or "clang++"),wasi()
    elseif id == "csharp" then
        managed_selection(task)
        build.compiler,build.linker = compiler("dotnet"),wasi()
    else
        requires = false
        build.linker = "missing: the linker is built into the compiler and reports no version"
        if id == "assemblyscript" then
            build.compiler = compiler("node",{path.join(tools.tool(task,"asc"),"bin/asc.js"),"--version"})
        elseif id == "c3" then build.compiler = compiler("c3c")
        else build.compiler = compiler(id,{"version"}) end
    end
    entry.required = requires and {"compiler","linker","artifacts"} or {"compiler","artifacts"}
    return requires
end

-- Keep the two lines of tool evidence ahead of both staging and publication.
function build(proof,entry,collect,produce)
    local needs_linker = collect()
    proof.require_tools(entry.build,needs_linker)
    return produce()
end
