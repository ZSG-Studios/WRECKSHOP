-- Names before the split have independent public inventories. Extra regressions
-- remain explicit here so that deleting a file and its registration cannot hide them.
local f = import("fixture", {rootdir=os.scriptdir(), anonymous=true})
local base = path.join(os.scriptdir(), "../../..")
local registry = import("core.registry", {rootdir=base, anonymous=true})
local data = import("core.data", {rootdir=base, anonymous=true})

local function join(...)
    local rows = {}
    for _, list in ipairs({...}) do f.append(rows, list) end
    return rows
end

local function expected(inventory)
    local function suite(name) return f.find(inventory.Suites, "live-" .. name) end
    local replacement, variants = suite("replacement-fixture"), suite("variants-fixture")
    local perf = {
        baseline="baseline", noFooter="missing-footer", writerGap="reported-writer-gap", hiddenGap="hidden-sequence-gap",
        wrongProcess="wrong-process", duplicateFrame="duplicate-frame", withheldPresentation="missing-presentation",
        insufficientInput="insufficient-input", latencyMiss="latency-miss", wrongExtent="wrong-extent", debt="boundary-debt",
        slowAuthority="slow-authority", headroomMiss="headroom-miss", oneSecond="one-second-stall",
        exactly99="exactly-99-percent", below99="below-99-percent", unreviewed="unreviewed-gates", shortWindow="short-window",
        lateTickInside="late-tick-inside-window", slowFirstTick="shifted-start-slow-first-tick", absentClient="absent-client-capture",
        ["failed-run-steady"]="failed-run-steady", ["failed-run-h11"]="failed-run-h11",
        ["failed-run-viewer"]="failed-run-viewer", ["failed-run-frames"]="failed-run-frames",
        ["failed-run-timing"]="failed-run-timing",
        ["steady-host-trace-closure"]="steady-host-trace-closure",
        ["presentmon-intervals"]="presentmon-intervals", ["presentmon-refusals"]="presentmon-refusals"
    }
    local performance = {}
    for _, id in ipairs(suite("performance-fixture").Cases) do
        table.insert(performance, (assert(perf[id], "unknown performance selector " .. id)))
    end
    local rename = {positive="accept-25-authority-and-44-recipient-samples", missing="missing-b-entry-recipient",
        duplicate="duplicate-a-baseline-recipient", ["wrong-tick"]="wrong-recipient-tick",
        ["cross-session"]="cross-session-recipient", ["bad-number"]="string-body-revision", loss="dropped-trace-records"}
    local compare = {}
    for _, id in ipairs(suite("observation-fixture").Cases) do
        table.insert(compare, rename[id] or id)
        if id == "partial-effect" then f.append(compare, {"wrong-recovery-step", "stale-movement-revision"}) end
    end
    table.insert(compare, "unrecorded-subject")
    local rejoin = suite("rejoin-fixture")
    local receipts = {}
    for _, id in ipairs(rejoin.ReceiptCases) do table.insert(receipts, "receipt-" .. id) end
    local producers = {"graph-row-order", "compare-row-order", "observations-and-projection-rows", "trace-verdicts",
        "performance-and-h11-rows", "impairment-row-order", "pins-run-summary", "rejoin-plans-and-receipts"}
    local families = suite("offline-fixtures").Cases
    assert(#families == #producers, "offline producer count differs")
    for i, id in ipairs(producers) do assert(id:match("^[a-z]+") == families[i], "wrong producer for " .. id) end
    return {
        ["launch-graph"] = suite("role-graph-fixture").Cases,
        ["launch-trial-routing"] = suite("trial-routing-fixture").Cases,
        ["launch-fixtures"] = join(producers, {"barrier-evidence", "contact-review",
            "selected-row-envelope", "contact-host-revalidation", "selected-original-acceptance",
            "contact-join", "selected-row-source-change", "selected-row-producer-boundary"}),
        ["launch-pins"] = {"source-rows","incomplete-status","deleted-source","missing-source","reviewed-source","changed-source",
            "complete-stage","stock-identity","changed-tick-rate","diagnostic-identity","diagnostic-requires-stage",
            "unsupported-schema","public-schema-refused","changed-staged-byte","raw-definition-bytes","pin-data-roundtrip",
            "changed-client","changed-module","unexpected-stage-entry","stage-final-recheck-refusal"},
        ["gameplay-compare"] = compare,
        ["gameplay-observations"] = join(suite("normalizer-positive").Cases, suite("normalizer-negative").Cases),
        ["gameplay-impairment"] = suite("impairment-fixture").Cases,
        ["gameplay-trace"] = join(suite("trace-positive").Cases, suite("trace-negative").Cases),
        ["gameplay-replacement"] = join(replacement.Pass, {"extraction-only", "missing-observed-expiry"}, replacement.Refused, {
            "native-proof-after-footer", "missing-retirement-point", "missing-admission-point", "legacy-expiry-substitution",
            "wrong-retirement-reference", "foreign-clock-epoch", "disabled-timer", "retirement-at-deadline", "timing-accepted",
            "timing-missing-frame", "timing-malformed-sequence", "timing-missing-header", "timing-header-only"}),
        ["gameplay-variants"] = join({
            "crash-exit-at-cutoff", "crash-exit-after-cutoff", "clean-exit-nonzero",
            "retirement-wrong-peer", "retirement-wrong-player"
        }, variants.Pass, variants.Refused, {
            "live-original-after-frame", "crash-exit-before-replacement", "observer-missing-overlap",
            "observer-reversed-events", "observer-equal-observation-times", "observer-foreign-process",
            "observer-foreign-frame", "observer-already-exited", "observer-unknown-lifetime",
            "observer-missing-crash-exit", "observer-reversed-crash-start"}),
        ["gameplay-rejoin"] = join({
            "admission-at-deadline", "timeout-instead-of-replacement", "clean-exit-in-crash-proof",
            "overlap-after-exit", "attempt-after-exit", "reused-original-process", "changed-replacement-player",
            "foreign-retirement-host", "late-retirement-sequence", "historical-baseline-cue",
            "stale-baseline-owner", "gap-in-motion-window", "duplicate-generation-effect", "stale-motion-generation",
            "wrong-snapshot-schema", "foreign-native-process", "substituted-retirement-ref", "absent-native-point",
            "substituted-deadline-bits", "foreign-clock-epoch", "changed-native-admission-tick", "both-events-at-deadline"
        }, rejoin.Cases, {"latest-confirmation-at-dispatch", "physical-begin-before-cue", "first-eligible-confirmation",
            "last-confirmation-before-target", "before-first-eligible-confirmation", "confirmed-at-target",
            "confirmed-after-target", "missing-replacement-motion"}, receipts,
            {"portable-registry-command", "original-baseline-publication", "final-retirement-order", "killed-b-capture-partial-tail"}),
        ["rendering-performance"] = performance
    }
end

local function compare(folder, ids)
    local manifest = registry.read(folder)
    local observed = {}
    for _, item in ipairs(manifest.cases) do table.insert(observed, item.id) end
    local problems = f.compare(ids, observed)
    if #problems == 0 then
        for i, row in ipairs(manifest.cases) do
            assert(row.id == ids[i], "fixture order differs for " .. manifest.name .. "/" .. row.id)
            local stem = "cases/" .. row.id
            assert(row.file == stem .. ".json" or row.file == stem .. ".lua", "wrong source for " .. row.id)
        end
    end
    return problems
end

function registrations(ctx, work)
    local inventory = f.load(ctx)
    local all = expected(inventory)
    for name, ids in pairs(all) do
        local dir = path.join(ctx.root, "tools/tests/suites", name)
        f.expect(compare(dir, ids), {})
    end
    local pin = f.find(inventory.Suites, "live-pin-fixture")
    local fragments, vectors = {}, {}
    for _, id in ipairs(all["launch-pins"]) do
        local record = data.read(path.join(ctx.root, "tools/tests/suites/launch-pins/cases", id .. ".json"))
        if record.refuse then table.insert(fragments, record.refuse) end
        if record.stale_refusal then table.insert(fragments, record.stale_refusal) end
        if id == "changed-staged-byte" then
            for file, digest in pairs(record.changed) do
                assert(#digest == 64 and digest:match("^[A-F0-9]+$"), "invalid movement vector " .. file)
                table.insert(vectors, file)
            end
        end
    end
    local expected_refusals = join(pin.RefusalFragments, {"Unexpected public identity option: Schema"})
    f.expect(f.compare(expected_refusals, fragments), {})
    f.expect(f.compare(pin.MovementVectors, vectors), {})
    local rejoin = f.find(inventory.Suites, "live-rejoin-fixture")
    for i, id in ipairs(all["gameplay-rejoin"]) do
        local record = data.read(path.join(ctx.root, "tools/tests/suites/gameplay-rejoin/cases", id .. ".json"))
        if i <= #rejoin.LegacyDisproofs then
            assert(record.proof .. "|" .. record.expect == rejoin.LegacyDisproofs[i], "wrong legacy refusal for " .. id)
        elseif i <= #rejoin.LegacyDisproofs + #rejoin.NativeDisproofs then
            assert(record.expect == rejoin.NativeDisproofs[i - #rejoin.LegacyDisproofs], "wrong native refusal for " .. id)
        end
    end
    return all
end

function mutate(ctx, work, name, ids, old, new)
    local folder = path.join(work, name)
    f.copy(path.join(ctx.root, "tools/tests/suites", name), folder)
    local filename = path.join(folder, "suite.json")
    local manifest = data.read(filename)
    local reasons = {"results: missing case " .. old}
    for i, item in ipairs(manifest.cases) do
        if item.id == old then
            if new then
                item.id = new
                table.insert(reasons, "results: unexpected case " .. new)
            else table.remove(manifest.cases, i) end
            break
        end
    end
    os.mv(filename, path.join(folder, "original.json"))
    data.write(filename, manifest)
    f.expect(compare(folder, ids), reasons)
end
