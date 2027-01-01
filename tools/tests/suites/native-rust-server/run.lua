-- The server contract pins the original, supplemental and deadline selectors independently.
-- Group selectors and individual requests share the same server-only harness.
function run(ctx)
    local domain = path.join(ctx.root,"tools/pipeline/domains/backlog")
    local tools = import("common",{rootdir=domain,anonymous=true})
    local rust = import("rust",{rootdir=domain,anonymous=true})
    assert(ctx.name == "native-rust-server" and ctx.suite_dir == path.join(ctx.root,"tools/tests/suites",ctx.name),
           "Invalid server coordinator")
    assert((ctx.scope == "suite" and #ctx.cases == 235) or (ctx.scope == "case" and #ctx.cases == 1),
           "Incomplete native server request")
    for key,value in pairs(ctx.inputs) do
        assert(tools.option(key,value,ctx),"Invalid native server input " .. tostring(key))
    end
    local sources = import("rust_source",{rootdir=domain,anonymous=true})
    local rows = {}
    for i,entry in ipairs(ctx.cases) do
        assert(not ctx.cancelled() and entry.id:match("^[a-z0-9%-]+$") and entry.file == "cases/" .. entry.id .. ".json",
               ctx.name .. "/" .. entry.id .. " cancelled or misplaced")
        local row = tools.read_json(path.join(ctx.suite_dir,entry.file))
        assert(row.id == entry.id and entry.native_source == sources.parent(row.source),
               ctx.name .. "/" .. entry.id .. " wrong filter source")
        row.file,rows[i] = entry.file,row
    end
    return {suite=ctx.name,scope=ctx.scope,result="pass",cases=rust.run_batch(ctx,rows,"server")}
end
