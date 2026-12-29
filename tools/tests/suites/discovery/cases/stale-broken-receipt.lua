function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    f.write(path.join(work_dir, "source.txt"), "input")
    spec.paths = {"source.txt"}
    local receipt = launch.require_pass(spec)
    f.write(path.join(work_dir, "runs/2000-01-01_00-00-00/result.json"), '{ "subject": "work')
    f.write(path.join(work_dir, "runs/2999-01-01_00-00-00/result.json"), "")
    return f.expect(evidence.stale(work_dir), {
        "workspace/test/2000-01-01_00-00-00 invalid: the receipt cannot be read",
        "workspace/test/" .. receipt.run .. " current",
        "workspace/test/2999-01-01_00-00-00 invalid: the receipt cannot be read"
    })
end
