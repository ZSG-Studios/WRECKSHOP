function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local evidence = import("domains.verification.discovery.evidence", {rootdir = base, anonymous = true})
    local file = path.join(work_dir, "result.json")
    local before = path.join(work_dir, "before.json")
    f.write(file, "old")
    local binding = import("verification", {rootdir=path.join(base, "backends", ctx.host), anonymous=true})
    binding.hardlink(file, before)
    assert(io.readfile(before) == "old", "hardlink creation failed")
    local record = evidence.publish(work_dir, {subject="x", run="x", result="pass", exitCode=0})
    assert(io.readfile(before) == "old" and record.result == "pass" and #os.files(file .. ".*.new") == 0, "receipt overwritten in place")
    return true
end
