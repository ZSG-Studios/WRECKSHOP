function check(ctx, row, work_dir)
    local base = path.join(ctx.root, "tools/pipeline")
    local f = import("domains.verification.discovery.fixture", {rootdir = base, anonymous = true})
    local cargo = import("domains.verification.discovery.cargo", {rootdir = base, anonymous = true})
    local launch = import("domains.verification.discovery.launch", {rootdir = base, anonymous = true})
    local sample = import("domains.verification.discovery.sample", {rootdir = base, anonymous = true})
    local spec = launch.fixture(ctx, work_dir)
    local n = #spec.inventory.UnitTests.wreckshop_worker
    sample.edit(spec, n .. " passed;", (n + 1) .. " passed;")
    launch.require_failure(spec, "results: wreckshop_worker lists " .. n .. " tests, Cargo announced " .. n .. " and totalled " .. (n + 1))
    local valid = sample.block("demo", {"one"})
    local function problems(text) return cargo.verdict(text, {demo={"one"}}, {}, 0).problems end
    f.expect(problems(valid), {})
    for _, change in ipairs({{"ok%.", "FAILED."}, {"1 passed; 0 failed", "0 passed; 1 failed"},
                             {"1 passed; 0 failed; 0 ignored", "0 passed; 0 failed; 1 ignored"}, {"0 measured", "1 measured"}}) do
        f.expect(problems(valid:gsub(change[1], change[2])), {"results: demo Cargo verdict or status counts disagree with the test rows"})
    end
    local malformed = problems(valid:gsub("ok\n", "ok, ignored\n"))
    assert(table.concat(malformed, "\n"):find("results: unrecognized or misplaced Cargo test row", 1, true), "malformed row credited")
    f.expect(problems(valid .. valid:match("test result:.*")), {"results: expected one Cargo summary per test block"})
    return f.expect(problems(valid .. "test late ... ok\n"), {"results: unrecognized or misplaced Cargo test row"})
end
