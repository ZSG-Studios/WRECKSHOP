function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local box = import("domains.verification.discovery.sandbox", {rootdir = base, anonymous = true})
    local data = import("core.data", {rootdir=base, anonymous=true})
    local dir = box.checkout(ctx, work_dir, nil, true)
    box.selectors(dir)
    local file = path.join(dir, "tools/pipeline/domains/build/catalog.json")
    local catalog = data.read(file)
    assert(#catalog.Targets == 9 and catalog.Targets[4].Id == "zig", "wrong compiler inventory")
    f.replace(file, '"Id": "zig"', '"Id": "gone"')
    local code, failure = box.command(ctx, dir, {"addons"})
    assert(code ~= 0 and failure:find("missing package gone", 1, true), "compiler target was not rejected: " .. failure)
    -- The native guest suite is the portable execution path for the complete matrix.
    local status, log = box.command(ctx, dir, {"test-suite","native-guests"})
    assert(status ~= 0 and log:find("native-guests/zig-shared-abi-v2", 1, true) and
           log:find("SDK binding differs", 1, true), "missing Zig compiler was not attributed: " .. log)
    local files = os.files(path.join(dir, ".data/validation/verification/*/result.json"))
    assert(#files == 1, "expected a single failed matrix receipt")
    local record = data.read(files[1])
    local group = record.selections[1]
    assert(record.result == "fail" and group.suite == "native-guests" and group.result == "fail" and
           #group.requested == 9 and group.requested[4] == "zig-shared-abi-v2" and #group.observed == 0 and
           #group.completed == 0, "a missing target shrank the expected matrix")
    return true
end
