function check(ctx, row, work_dir)
    local rows = os.iorunv("git", {"-C", ctx.root, "ls-files", "--eol"})
    assert(#rows > 0, "no tracked files")
    for line in rows:gmatch("[^\r\n]+") do
        local attrs = line:match("attr/([^\t]*)")
        assert(attrs and (attrs:find("-text", 1, true) or attrs:find("eol=lf", 1, true)), "clone could change " .. line)
    end
    return true
end
