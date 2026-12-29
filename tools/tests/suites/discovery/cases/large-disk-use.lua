function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local gib = 1024 * 1024 * 1024
    local spec = launch.fixture(ctx, work_dir)
    spec.volume = function() return 5 * gib, 0 end
    local receipt = launch.require_pass(spec)
    assert(receipt.peakVolumeBytesAdded == 5 * gib, "lost high bits in retained peak volume usage")
    return true
end
