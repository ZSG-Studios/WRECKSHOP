-- Pin capture embeds an independently written H11 designation (WS-143). It
-- checks the bytes, terms and input pins, and never supplies any of them.
function check(ctx, work)
    local opts = {rootdir=ctx.root, anonymous=true}
    local json = import("core.base.json", {anonymous=true})
    local pcall = import("lib.lua.pcall", {anonymous=true})
    local data = import("tools.pipeline.core.data", opts)
    local capture = import("tools.pipeline.domains.launch.capture", opts)
    local status = import("tools.pipeline.domains.launch.status", opts)
    local plan = path.join(ctx.root, "tools/pipeline/domains/gameplay/plan")
    local stock = path.join(plan, "stock.json")
    local inputs = {ScenarioSha256=hash.sha256(stock):upper(), HookSha256=string.rep("B", 64)}
    local source = {SourceSha256=string.rep("C", 64)}
    local designation = "independently reviewed original H11 designation required"
    local correspondence = "original H11 reviewed input correspondence differs"

    local count = 0
    local function published(document)
        count = count + 1
        local file = path.join(work, "review-" .. count .. ".json")
        io.writefile(file, json.encode(document), {encoding="binary"})
        return file, hash.sha256(file):upper()
    end
    local function supplied(change, removed)
        local review = {SchemaVersion=1, Kind="SupervisedH11", ScriptParticipant="A:1", OpenSeconds=30,
            AlignedTick=1800, SetupReviewRef="offline-review", ScenarioSha256=inputs.ScenarioSha256,
            SourceSha256=source.SourceSha256, HookSha256=inputs.HookSha256}
        for key, value in pairs(change or {}) do review[key] = value end
        if removed then review[removed] = nil end
        return review
    end
    local function embed(file, sha, flags)
        local selected = {["review-input"]=file, ["review-input-sha256"]=sha, ["scenario-file"]=stock}
        for key, value in pairs(flags or {}) do selected[key] = value end
        return capture.reviewed_setup({root=ctx.root}, selected, inputs, source, data)
    end
    local function refuses(callback, reason)
        local ok, failure = pcall(callback)
        assert(not ok and tostring(failure):find(reason, 1, true), "wrong refusal: " .. tostring(failure))
    end

    -- The embedded fields are the reviewer's own, and the provider's check accepts them.
    local file, sha = published(supplied())
    local fields, observed, kind = embed(file, sha)
    assert(kind == "H11" and observed == sha and fields.H11StartupSelectionSha256 == sha and
        path.absolute(fields.H11StartupSelectionFile, ctx.root) == path.absolute(file), "review identity was lost")
    for key, value in pairs(supplied()) do
        assert(fields.H11StartupSelection[key] == value, "reviewed field changed: " .. key)
    end
    local pins = {ScenarioSha256=inputs.ScenarioSha256, SourceSha256=source.SourceSha256, HookSha256=inputs.HookSha256}
    assert(status.h11_selection(fields.H11StartupSelection, pins, data), "provider refused the embedded review")

    -- Capture writes no designation of its own.
    assert(embed(nil, nil) == nil, "capture supplied an unreviewed selection")
    refuses(function() status.h11_selection(nil, pins, data) end, designation)
    refuses(function() embed(file, string.rep("D", 64)) end, "gameplay evidence differs from independent pin")

    for _, row in ipairs({{"SchemaVersion", 2}, {"ScriptParticipant", "B:1"}, {"OpenSeconds", 29},
                          {"AlignedTick", 1801}, {"SetupReviewRef", " "}, {"SetupReviewRef", string.rep("r", 257)},
                          {"Extra", true}}) do
        local changed, digest = published(supplied({[row[1]]=row[2]}))
        refuses(function() embed(changed, digest) end, designation)
    end
    for _, key in ipairs({"ScriptParticipant", "OpenSeconds", "AlignedTick", "SetupReviewRef"}) do
        local changed, digest = published(supplied(nil, key))
        refuses(function() embed(changed, digest) end, designation)
    end
    for _, key in ipairs({"ScenarioSha256", "SourceSha256", "HookSha256"}) do
        local changed, digest = published(supplied({[key]=string.rep("E", 64)}))
        refuses(function() embed(changed, digest) end, correspondence)
        changed, digest = published(supplied(nil, key))
        refuses(function() embed(changed, digest) end, correspondence)
    end
    local scenario = "H11 review requires the original ordinary stock scenario"
    refuses(function() embed(file, sha, {["scenario-file"]=path.join(plan, "display.json")}) end, scenario)
    refuses(function() embed(file, sha, {["trial-mode"]="GameplayZero"}) end, scenario)

    -- An ordinary Full review keeps its own route, and no other kind reaches H11.
    local frozen = data.read(path.join(plan, "pins.json"))
    local full = {SchemaVersion=1, Case="FullDisplay", ScenarioSha256=inputs.ScenarioSha256,
        MapSha256=frozen.LegacyMapSha256, SourceSha256=source.SourceSha256, HookSha256=inputs.HookSha256,
        ReviewRef="offline-selection"}
    local full_file, full_sha = published(full)
    local selected, digest, label = embed(full_file, full_sha)
    assert(label == "Full" and digest == full_sha and selected.D29StartupSelectionSha256 == full_sha and
        selected.D29StartupSelection.Case == "FullDisplay" and selected.H11StartupSelection == nil,
        "Full review lost its route")
    local other, other_sha = published(supplied({Kind="Unsupervised"}))
    refuses(function() embed(other, other_sha) end, "missing reviewed D29 selection")
    return {embedded=true, refusedReviews=count - 2}
end
