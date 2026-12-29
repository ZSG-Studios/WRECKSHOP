function run(t)
    local event = t.sample()
    local first = t.api.resolve(t.view, event, t.ledger)
    if first.Reason ~= "recheck-existing-owner" or first.Key ~= t.expectedKey then return false end
    local restored = {[first.Key] = true}
    return t.reason("already-reviewed", event, t.api.view(t.queue, 7), restored)
end
