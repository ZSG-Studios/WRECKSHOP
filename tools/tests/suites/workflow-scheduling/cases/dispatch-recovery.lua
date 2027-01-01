local function missed_check(t)
    local gap = {Role="Warden", Thread="thread-2", Assignment="review", Revision=t.scope,
                 LastPass=100, Due=400, Now=410, AnyTurn=true, Control="allowed",
                 Authorized=true, Reconciled=true, State="idle"}
    local seen = {}
    local function decide() return t.api.recovery_check(gap, seen) end
    local f = t.fixture("dispatch_fixtures")
    f.review.MissedCheck, f.review.RecoveryHistory = gap, seen
    local first = f.turn().Recovery
    if not first.Wake or first.From ~= 400 or first.Through ~= 410 then return false end
    for _, state in ipairs({"active", "unknown"}) do
        gap.State = state
        if decide().Wake then return false end
    end
    gap.State = "idle"
    for _, control in ipairs({"paused", "stopped", "stage-boundary"}) do
        gap.Control = control
        if decide().Wake then return false end
    end
    gap.Control, gap.AnyTurn = "allowed", false
    if decide().Wake or decide().Reason ~= "uncovered" then return false end
    gap.AnyTurn, gap.Authorized = true, false
    if decide().Wake then return false end
    gap.Authorized, gap.Reconciled = true, false
    if decide().Wake then return false end
    gap.Reconciled, gap.Now = true, 399
    if decide().Wake then return false end
    gap.Now = 411
    for _, state in ipairs({"reserved", "SENT", "DENIED"}) do
        seen[first.Key] = state
        if decide().Wake or decide().Reason == "verified" then return false end
    end
    if f.turn().Recovery.Reason ~= "denied" then return false end
    seen[first.Key] = "SENT"
    gap.Result = {Role=gap.Role, Thread=gap.Thread, Assignment=gap.Assignment, Revision=t.other,
                  ProofPin=t.waiterPin, At=405, Full=true}
    if decide().Reason == "verified" then return false end
    gap.Result.Revision, gap.Result.Full = gap.Revision, false
    if decide().Reason == "verified" then return false end
    gap.Result.Full, gap.Result.At = true, 399
    if decide().Reason == "verified" then return false end
    gap.Result.At = 405
    local fresh = decide()
    if fresh.Wake or fresh.Reason ~= "verified" or fresh.Through ~= 405 then return false end
    -- A fresh full pass cannot fill the missed interval or verify the next one.
    gap.LastPass, gap.Due, gap.Now = 405, 705, 706
    local later = decide()
    return later.Wake and later.Key ~= first.Key and later.From == 705
end

function run(t)
    if not missed_check(t) then return false end
    local bundled = t.fixture("dispatch_fixtures")
    bundled.split()
    local bundle = bundled.persist().Ready[1]
    bundled.previous = bundled.turn().Checkpoint
    if not bundled.previous then return false end
    for _, slice in ipairs(bundle.Slices) do
        bundled.delivery.Ledger[slice.Attempt].Envelope = t.api.fingerprint({slice.Attempt})
    end
    if not bundled.held() then return false end
    local f = t.fixture("dispatch_fixtures")
    local first = f.persist()
    if #first.Ready ~= 2 then return false end
    local a = first.Ready[1].Slices[1]
    f.sent(a)
    f.queue = f.queue .. "\n"
    f.review.QueuePin = t.api.pin(f.queue)
    f.delivery.QueuePin = f.review.QueuePin
    f.a.InputPin, f.a.Dispatch.InputPin = t.other, t.other
    f.a.WritePaths = {"src/moved.rs"}
    f.review.Work = {f.b, f.a}
    local restored = f.turn()
    if #restored.Handoff.Ready ~= 0 or restored.Deferred.A ~= "claim-conflict"
        or restored.Deferred.B ~= "claimed" or restored.Handoff.Status[a.Attempt] ~= "SENT" then return false end
    if restored.Handoff.Held.A ~= "input-changed" then return false end
    f.previous = restored.Checkpoint
    local ledger = f.delivery.Ledger
    f.delivery.Ledger = {}
    if not f.held() then return false end
    f.delivery.Ledger = t.api.clone(ledger)
    f.delivery.Ledger[a.Attempt].Events[1].DeliveryId = "replaced"
    if not f.held() then return false end
    f.delivery.Ledger = ledger
    f.delivery.Ledger[a.Attempt].Work.Thread = "other"
    return f.held()
end
