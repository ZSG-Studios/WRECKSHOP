-- For native launch and gameplay consumers of independently bound, closed public evidence.
-- The caller supplies the original binding reference. Never derive its expected pin here.
function review(ctx, kind, binding, expected)
    local routes = {["full-display"]=true, ["viewer-display"]=true, ["h11-public"]=true}
    assert(routes[kind] and type(expected) == "string" and #expected == 64 and
           expected:match("^[0-9A-F]+$"), "Missing reviewed rendering evidence identity")
    assert(not ctx.cancelled(), "Cancelled before " .. kind)
    local source = path.absolute(binding, ctx.root)
    assert(not os.islink(source) and os.isfile(source) and hash.sha256(source):upper() == expected,
           "Changed or unavailable " .. kind .. " binding")
    if kind == "full-display" then
        -- The analyzer takes any file with a matching digest, so its origin is checked here.
        local gameplay = path.join(ctx.root, "tools/pipeline/domains/gameplay")
        local data = import("data", {rootdir=path.join(ctx.root, "tools/pipeline/core"), anonymous=true})
        data = import("session.identity", {rootdir=gameplay, anonymous=true}).codec(gameplay, data)
        local src = import("session.sources", {rootdir=gameplay, anonymous=true})
        import("compare.origin", {rootdir=gameplay, anonymous=true}).read(source, src, data,
            "full-display-input.json", "fullDisplayInput")
    end
    local work = path.join(ctx.work_dir, "rendering-" .. kind)
    assert(not os.exists(work) and not os.islink(work), "Existing evidence receipt")
    os.mkdir(work)
    local runner = import("runner", {rootdir=path.join(ctx.root, "tools/pipeline/domains/rendering"), anonymous=true})
    local exe = runner.analyzer(ctx, work)
    assert(not ctx.cancelled(), "Cancelled before " .. kind .. " correlation")
    local output = path.join(work, "public.json")
    local build = import("tools.pipeline.domains.build.process", {rootdir=ctx.root, anonymous=true})
    local status = build.guarded(ctx.host, function()
        local code = os.execv(exe, {"--" .. kind, source, expected, output}, {try=true, curdir=ctx.root})
        return code
    end)
    assert(status == 0 and os.isfile(output) and os.filesize(output) > 0 and not ctx.cancelled()
        and hash.sha256(source):upper() == expected, "Incomplete " .. kind .. " evidence")
    -- The native file retains full-width counters. Avoid a round trip through Lua numbers.
    return {sourceSha256=expected, path=output, sha256=hash.sha256(output):upper()}
end
