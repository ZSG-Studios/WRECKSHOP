function run(t)
    local event = t.sample()
    local first = t.api.resolve(t.view, event, t.ledger)
    if first.Reason ~= "recheck-existing-owner" or first.Key ~= t.expectedKey then return false end
    t.ledger[first.Key] = true
    return t.reason("already-reviewed", event, t.view, t.ledger)
end
