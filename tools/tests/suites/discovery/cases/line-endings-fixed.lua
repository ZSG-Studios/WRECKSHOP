function check(ctx, row, work_dir)
    local build = import("tools.pipeline.domains.build.process", {rootdir = ctx.root, anonymous = true})
    local rows = build.guarded(ctx.host, function()
        local text = os.iorunv("git", {"-C", ctx.root, "ls-files", "--eol"})
        return text
    end)
    assert(#rows > 0, "no tracked files")
    for line in rows:gmatch("[^\r\n]+") do
        local attrs = line:match("attr/([^\t]*)")
        assert(attrs and (attrs:find("-text", 1, true) or attrs:find("eol=lf", 1, true)), "clone could change " .. line)
    end
    return true
end
