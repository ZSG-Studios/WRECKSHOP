-- Stand-ins implement the existing Cargo and worker fixture boundary, never the verdict.
local cargo = import("cargo", {rootdir = os.scriptdir(), anonymous = true})
local f = import("fixture", {rootdir = os.scriptdir(), anonymous = true})

function block(binary, names)
    local lines = {"     Running unittests main.rs (.data/build/debug/deps/" .. binary .. "-0123456789abcdef)",
                   "running " .. #names .. " tests"}
    for _, name in ipairs(names) do table.insert(lines, "test " .. name .. " ... ok") end
    table.insert(lines, "test result: ok. " .. #names .. " passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.01s")
    return table.concat(lines, "\n") .. "\n"
end

function create(ctx, work)
    local inventory = f.load(ctx)
    local sets = cargo.names(inventory, ctx.host, false)
    local sample = {work = work, host = ctx.host, inventory = inventory, blocks = {}, catalog = table.concat(inventory.Catalog, "\n"),
                    order = {"wreckshop", "wreckshop_worker", "cli", "wreckshop_dotnet_pack", "wreckshop_world", "world"}}
    for _, name in ipairs(sample.order) do sample.blocks[name] = block(name, sets[name]) end
    return sample
end

function edit(sample, old, new)
    local text = sample.blocks.wreckshop_worker
    local first, last = text:find(old, 1, true)
    assert(first, "no worker row for " .. old)
    sample.blocks.wreckshop_worker = text:sub(1, first - 1) .. new .. text:sub(last + 1)
end

function extra(sample, line, ignored)
    local n = #sample.inventory.UnitTests.wreckshop_worker
    edit(sample, "running " .. n .. " tests", "running " .. (n + 1) .. " tests")
    edit(sample, "test result:", line .. "\ntest result:")
    if ignored then edit(sample, "0 ignored;", "1 ignored;")
    else edit(sample, n .. " passed;", (n + 1) .. " passed;") end
end

function remove(sample, name)
    local set = sample.inventory.UnitTests.wreckshop_worker
    local n = #set
    for i, item in ipairs(set) do
        if item == name then table.remove(set, i); break end
    end
    assert(#set == n - 1, "missing worker inventory witness " .. name)
    edit(sample, "test " .. name .. " ... ok\n", "")
    edit(sample, "running " .. n .. " tests", "running " .. (n - 1) .. " tests")
    edit(sample, n .. " passed;", (n - 1) .. " passed;")
end

function execute(sample)
    return function(args)
        local args_text = " " .. table.concat(args, " ") .. " "
        assert(args_text:find(" --offline ", 1, true) and args_text:find(" --locked ", 1, true), "unlocked or online fixture request")
        if args[1] == "run" then
            sample.catalog_called = true
            if not args_text:find(" -- --catalog ", 1, true) then return "", 1 end
            if sample.catalog_failure then raise("catalog cannot start") end
            return sample.catalog, sample.catalog_exit or 0
        end
        assert(args[1] == "test", "unexpected Cargo operation")
        local worker = args_text:find(" -p wreckshop-worker ", 1, true)
        local order = worker and (sample.worker_order or {"wreckshop_worker", "cli"}) or sample.order
        local output = {}
        for _, binary in ipairs(order) do table.insert(output, assert(sample.blocks[binary])) end
        local file = path.join(sample.work, "cargo.log")
        f.write(file, table.concat(output) .. (sample.extra or ""))
        return io.readfile(file), sample.exit or 0
    end
end
