-- A selected comparison never enters regeneration. The two Rust cases share
-- one locked, offline resolution while the website and pin checks need none.
local ids = {"rust-list","rust-texts","website-list","upstream-revisions","tool-versions","website-bundle","literal-cache-home"}

local function bridge(ctx)
    return import("tools.pipeline.domains.build.lifecycle_bridge", {rootdir=ctx.root})
end

local function compare(ctx, native, tool, state, id, work)
    local e = tool.env
    local request = {id=id, work=work}
    if id == "rust-list" or id == "rust-texts" or id == "generate" then
        if not state.metadata then
            local home = e.cargo_home
            assert(type(home) == "string" and path.is_absolute(home), "expected an absolute Cargo home")
            native.invoke(ctx,tool,"notices",{id="cache",home=home})
            local text = tool.core.cargo(ctx, {"metadata","--format-version","1","--all-features","--locked","--offline"},
                                        {curdir=ctx.root})
            state.metadata = path.join(e.temp,"notice-metadata.json")
            assert(not os.exists(state.metadata), "metadata destination in use")
            io.writefile(state.metadata,text)
        end
        if id ~= "rust-texts" and not state.tree then
            local pin = native.reference_pin(ctx,"rust")
            local tree = tool.core.cargo(ctx, {"tree","--workspace","--target",pin.Target,"--edges","normal,build",
                "--prefix","none","--format","{p}","--locked","--offline"}, {curdir=ctx.root})
            state.tree = path.join(e.temp,"notice-tree.txt")
            assert(not os.exists(state.tree), "tree destination in use")
            io.writefile(state.tree,tree)
        end
        request.metadata, request.tree = state.metadata, state.tree
        request.write = id == "generate"
    end
    return native.invoke(ctx,tool,"notices",request)
end

local function options(ctx, command)
    ctx.inputs = ctx.inputs or {}
    for key,value in pairs(ctx.inputs) do
        assert(bridge(ctx).platform_input(ctx,key,value) or ((key=="Data" or key=="CargoHome") and type(value)=="string" and path.is_absolute(value)) or
               (command and key=="Check" and type(value)=="boolean"), "unexpected notice option " .. key)
    end
end

local function checked_dir(dir)
    dir = path.absolute(dir)
    assert(os.isdir(dir) and not dir:find("$(",1,true), "invalid notice directory " .. dir)
    local parent = dir
    while parent and #parent > 0 do
        local checked = os.host() == "windows" and parent:match("^%a:$") and parent .. "/" or parent
        assert(not os.islink(checked), "linked notice directory " .. checked)
        if checked ~= parent then break end
        local next_dir = path.directory(parent)
        if next_dir == parent then break end
        parent = next_dir
    end
    return dir
end

-- Alternative prepared caches still use the backend's pins, Cargo configuration
-- checks, verified Zig shims and workspace-local compilation outputs.
local function backend(ctx, e, core)
    if not ctx.inputs.Data and not ctx.inputs.CargoHome then return core end
    if ctx.inputs.Data then
        local data = checked_dir(ctx.inputs.Data)
        local old = e.rust
        e.rust = checked_dir(path.join(data, path.relative(old, e.data)))
        local function update(file)
            return path.join(e.rust, path.relative(file, old))
        end
        e.cargo, e.rustc, e.lld = update(e.cargo), update(e.rustc), update(e.lld)
        e.envs.RUSTC, e.envs.RUSTDOC = e.rustc, update(e.envs.RUSTDOC)
        if e.binding.relocate_notice_linker then e.binding.relocate_notice_linker(e) end
        local parts = path.splitenv(e.envs.PATH)
        for i, dir in ipairs(parts) do
            if dir == path.join(old,"bin") or dir == path.join(old,"lib/rustlib",e.target_triple,"bin") then
                parts[i] = update(dir)
            end
        end
        e.envs.PATH = table.concat(parts, path.envsep())
        e.cargo_home = path.join(data, path.relative(e.cargo_home,e.data))
    end
    e.cargo_home = checked_dir(ctx.inputs.CargoHome or e.cargo_home)
    e.envs.CARGO_HOME = e.cargo_home
    local cargo = bridge(ctx).module(ctx, "cargo")
    return {cargo = function(current, argv, opt)
        return cargo.invoke(current, e, argv, opt)
    end}
end

function run(ctx)
    options(ctx,true)
    local args = ctx.args or {}
    assert(#args <= 1 and (not args[1] or args[1]=="check" or args[1]=="generate"), "use notices [check|generate]")
    local check = args[1]=="check" or ctx.inputs.Check == true
    assert(not (args[1]=="generate" and check), "conflicting notice selections")
    local native = bridge(ctx)
    local tool = native.prepare(ctx,backend)
    if not check then
        local result = compare(ctx,native,tool,{},"generate",tool.env.temp)
        assert(result.id=="generate" and result.result=="pass", "notice regeneration failed")
        print("Updated third-party notices and Rust license texts")
        return result
    end
    local state, failures = {}, {}
    for _,id in ipairs(ids) do
        assert(not ctx.cancelled or not ctx.cancelled(), "cancelled before notice check")
        try {
            function()
                local result = compare(ctx,native,tool,state,id,tool.env.temp)
                assert(result.id==id and result.result=="pass", "notice comparison failed")
            end,
            catch { function(err) table.insert(failures, id .. ": " .. tostring(err)) end }
        }
    end
    if #failures > 0 then raise("%s", table.concat(failures,"\n")) end
    print("Notices match the lockfiles and pins.")
    return true
end

function verify(ctx)
    options(ctx,false)
    local native, state = bridge(ctx), {}
    return native.cases(ctx,ids,function(tool,id,spec,work)
        return compare(ctx,native,tool,state,id,work)
    end,backend)
end
