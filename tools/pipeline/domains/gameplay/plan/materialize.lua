local bytes = import("core.base.bytes", {anonymous = true})
local function digest(s) return hash.sha256(bytes.new(s)):upper() end
local roles = {["A:1"]="A", ["B:1"]="B", ["B:2"]="BClean", ["B:3"]="BCrash"}

function same(x, y)
    if type(x) ~= type(y) then return false end
    if type(x) ~= "table" then return x == y end
    for k, v in pairs(x) do if not same(v, y[k]) then return false end end
    for k in pairs(y) do if x[k] == nil then return false end end
    return true
end

function annotation_digest()
    return "3D04B24333390B66EA4307EA8DEAD838659A649FC1BDE6C4BD34B707E18D1D2F"
end

function load_inputs(dir)
    -- core.base.json reads every integer as a float, and the plan writers then
    -- spell a tick 1120.0. Decode as the live planner does.
    local data = import("data", {rootdir = path.join(os.scriptdir(), "../../../core"), anonymous = true})
    local pins = data.read(path.join(dir,"pins.json"))
    local function read(name, sha)
        local file = path.join(dir,name .. ".json")
        assert(not os.islink(file) and hash.sha256(file):upper() == sha:upper(), "changed gameplay input " .. name)
        return data.read(file)
    end
    local stock = read("stock", pins.StockDigest)
    local display = read("display", pins.DisplayDigest)
    local oracle = read("../compare/checkpoints", pins.OracleDigest)
    local receipt = read("receipt", "5F2681C84CB11C9A911F896CF7C1F5B2E7A0FDB465A50773BC580D163E5B2540")
    local annotation = read("annotation", annotation_digest())
    assert(stock.SchemaVersion == 1 and stock.TickRateHz == 60 and stock.InputLeadTicks == 6)
    assert(stock.StrideMm == 10 and #stock.Samples == 25 and #oracle == 25 and #stock.Steps == 46)
    local deliveries = 0
    for i, s in ipairs(oracle) do
        local source = stock.Samples[i]
        assert(source.Id == s.Id and source.Owner == s.Owner and source.Xmm == s.Xmm)
        deliveries = deliveries + #s.To
    end
    assert(deliveries == 44 and #display.DisplayFences == 3)
    return stock, display, receipt, annotation, pins
end

function script(blocks, anchor)
    local lines, previous = {}, -1
    for _, block in ipairs(blocks) do
        local n, a = block.Count or 1, block.Action
        assert(n >= 1 and n <= 20 and n % 1 == 0 and block.Tick % 1 == 0 and block.Tick >= 6)
        assert(a == "left" or a == "right" or (n == 1 and (a == "take" or a == "release")))
        for i = 0, n-1 do
            local tick = anchor + block.Tick + i
            assert(tick > previous and tick <= 9007199254740991)
            previous = tick
            table.insert(lines, string.format("%.0f %.0f %s\n", tick - 6, tick, a))
        end
    end
    assert(#lines > 0)
    return table.concat(lines)
end

-- Historical paths are compared as immutable labels. No fixture path is opened.
function materialize(stock, display, anchor, receipt, work)
    local p = {SchemaVersion=1, Subject=stock.Subject, Experience=stock.Experience,
        AnchorTick=anchor, BeforeB=stock.BeforeB, MinimumAnchorLeadTicks=stock.MinimumAnchorLeadTicks,
        Scripts={}, Steps={}, BlankSteps=stock.BlankSteps, ProtectedControls={},
        ProtocolSha256=receipt.Pins.ProtocolSha256, ConnectionHooksSha256=receipt.Pins.HookSha256,
        Commit=receipt.Pins.Commit, ArtifactSha256=receipt.Pins.ArtifactSha256,
        Signals={["host-ready"]={Kind="HostReady", Stream="trace", SourceRole="Host"},
                 ["blank-menu-camera"]={Kind="BlankMenuCamera", SourceRole="Blank"}}}
    assert(anchor % 1 == 0 and anchor >= stock.MinimumAnchorLeadTicks)
    local count = 0
    for key in pairs(receipt.Scripts) do
        if not stock.Scripts[key] then return nil, "script membership" end
        count = count + 1
    end
    if count ~= 3 then return nil, "script membership" end
    for key, blocks in pairs(stock.Scripts) do
        local role, ref = roles[key], receipt.Scripts[key]
        local content = script(blocks, anchor)
        local sha = digest(content)
        local label = "scenario-inputs/" .. role .. ".txt"
        if anchor == receipt.AnchorTick then
            if not ref or ref.Role ~= role or ref.Sha256 ~= sha or
               ref.Path:gsub("\\","/") ~= receipt.ScratchDirectory:gsub("\\","/") .. "/" .. label then return nil, "script reference" end
            label = ref.Path
        end
        p.Scripts[key] = {Path=label, Sha256=sha}
        if work then
            local file = path.join(work, role .. ".txt")
            assert(not os.exists(file) and not os.islink(file), "preserving prior script evidence")
            local stream = assert(io.open(file,"wb"))
            stream:write(content)
            stream:close()
            assert(hash.sha256(file):upper() == sha, "script write differs")
        end
    end
    local b, waiting = nil, {}
    for _, src in ipairs(stock.Steps) do
        local row = {}
        for k, v in pairs(src) do row[k] = v end
        if row.Before then row.BeforeTick, row.Before = anchor + row.Before, nil end
        if row.Action == "Control" then
            row.Provider = "Daybreak"
            table.insert(p.ProtectedControls, row.Control)
        elseif row.Action == "Start" and row.Role ~= "Host" then
            local player = row.Role
            local key = string.format("%s:%.0f", player, row.Attempt)
            row.Player, row.Participant, row.Role = player, key, assert(roles[key])
            if player == "B" then b = row.Role end
            if row.Script then
                assert(row.Script == key)
                row.Script, row.ScriptSha256 = p.Scripts[key].Path, p.Scripts[key].Sha256
            end
        elseif row.Role == "B" then row.Role = assert(b) end
        if row.Action == "Wait" then waiting[row.Signal] = row.Role end
        table.insert(p.Steps, row)
    end
    for _, sample in ipairs(stock.Samples) do
        local role = assert(waiting[sample.Id])
        local event = {SourceRole=role, Stream=role == "Host" and "trace" or "stdout"}
        if sample.By then
            event.Kind, event.ByTick = "FirstBaseline", anchor + sample.By
            event.Attempt = tonumber(sample.Attempt:sub(3))
            assert(roles[sample.Attempt] == role)
        else
            event.Kind, event.Tick = "ConfirmedTick", anchor + sample.Tick
            if sample.RequiresPeerExpiry then
                local x = sample.RequiresPeerExpiry
                assert(x.Attempt == "B:2" and x.TimeoutSeconds == 10 and x.Before == 3440)
                event.Kind = "ConfirmedTickAfterPeerExpiry"
                event.RequiresPeerExpiry = {Player="B", Attempt=2, TimeoutSeconds=x.TimeoutSeconds,
                    BeforeTick=anchor + x.Before, ProcessRole=roles[x.Attempt]}
            end
        end
        p.Signals[sample.Id] = event
    end
    local schedule = {SchemaVersion=1, AnchorTick=anchor, Requests={}}
    for _, fence in ipairs(display.DisplayFences) do
        local item = {Step=fence.Step, PriorTick=p.Signals[fence.Prior].Tick, SampleTick=p.Signals[fence.Sample].Tick,
                       WakeTick=anchor + fence.Wake, BeforeTick=anchor + fence.Before}
        assert(item.PriorTick < item.WakeTick and item.WakeTick < item.BeforeTick and item.BeforeTick < item.SampleTick)
        table.insert(schedule.Requests, item)
    end
    return p, schedule
end

function projection(original, schedule, display, anchor, exercise)
    assert(original and (exercise == "FullDisplay" or exercise == "AddonDenial"))
    local plan = {}
    for k, v in pairs(original) do plan[k] = v end
    plan.Steps, plan.ProtectedControls = {}, {}
    plan.D29Exercise = exercise
    if exercise == "FullDisplay" then plan.FullDisplay = schedule end
    for _, r in ipairs(original.Steps) do
        if not (exercise == "FullDisplay" and (r.Control == "grants-restored" or r.Control == "contact-hidden")) then
            local row = {}
            for k, v in pairs(r) do row[k] = v end
            if exercise == "FullDisplay" and r.Control == "position-hidden" then
                row.Control = "grants-restored"
                row.BeforeTick = anchor + display.ResumeMovementBefore
            end
            if row.Control then table.insert(plan.ProtectedControls,row.Control) end
            table.insert(plan.Steps,row)
        end
    end
    return plan
end

function project(stock, display, anchor, receipt, exercise, work)
    local original, schedule = materialize(stock, display, anchor, receipt, work)
    return original, projection(original, schedule, display, anchor, exercise)
end
