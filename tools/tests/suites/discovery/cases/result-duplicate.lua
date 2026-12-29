function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    return f.expect(f.compare({"a", "b"}, {"a", "a", "b"}), {"results: duplicate case a"})
end
