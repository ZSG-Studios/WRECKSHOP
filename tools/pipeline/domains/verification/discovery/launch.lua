-- Exercise the portable command and receipt boundary with an injected process backend.
local f = import("fixture", {rootdir = os.scriptdir(), anonymous = true})
local cargo = import("cargo", {rootdir = os.scriptdir(), anonymous = true})
local evidence = import("evidence", {rootdir = os.scriptdir(), anonymous = true})
local sample = import("sample", {rootdir = os.scriptdir(), anonymous = true})

function fixture(ctx, work)
    return sample.create(ctx, work)
end

function workspace(dir, options, backend)
    local id = hash.uuid4()
    local receipt = {subject = "workspace/test", run = id, started = os.time(), result = "incomplete",
                     build = {}, required = {"compiler", "linker"}, exitCode = 1}
    if options.paths then
        receipt.paths = options.paths
        receipt.inputs = evidence.snapshot(dir, options.paths)
    end
    try {
        function()
            backend.admit()
            receipt.build.compiler = backend.version("rustc")
            receipt.build.linker = backend.version("rust-lld")
            local result = cargo.workspace(options.inventory, options.host, backend.execute)
            receipt.counts, receipt.skipped = result.counts, result.skipped
            receipt.error = table.concat(result.problems, "\n")
            if #result.problems == 0 then receipt.result, receipt.exitCode = "pass", 0
            else receipt.result = "fail" end
        end,
        catch {function(err) receipt.result, receipt.error = "fail", tostring(err) end}
    }
    if backend.volume then
        local start, minimum = backend.volume()
        assert(start >= 0 and minimum >= 0, "invalid disk measurement")
        receipt.peakVolumeBytesAdded = math.max(0, start - minimum)
    end
    receipt.finished = os.time()
    return evidence.publish(path.join(dir, "runs", id), receipt)
end

function run(spec)
    return workspace(spec.work, spec, {
        admit = function()
            if spec.refused then raise("toolchain refused") end
        end,
        version = function()
            spec.asked_version = true
            return spec.version or "stub 1.0"
        end,
        execute = sample.execute(spec),
        volume = spec.volume
    })
end

function require_pass(spec)
    local receipt = run(spec)
    assert(receipt.exitCode == 0 and receipt.result == "pass" and spec.catalog_called, receipt.error or "failed workspace control")
    assert(receipt.counts.expected > 0 and receipt.counts.executed == receipt.counts.expected and
           receipt.counts.passed == receipt.counts.expected, "missing workspace cases")
    return receipt
end

function require_failure(spec, reason)
    local receipt = run(spec)
    assert(receipt.exitCode ~= 0 and receipt.result == "fail" and receipt.error:find(reason, 1, true),
           "expected " .. reason .. ", found " .. tostring(receipt.error))
    return receipt
end
