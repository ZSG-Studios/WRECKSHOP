function run(t)
    local event = t.sample()
    event.Successor.State = "pending"
    local before = t.api.resolve(t.view, event, t.ledger)
    event.Successor.State = "passed-released"
    local after = t.api.resolve(t.view, event, t.ledger)
    return before.Reason == "no-positive-release" and before.Key == nil
        and after.Reason == "recheck-existing-owner" and after.Task == "S7-C"
        and after.Owner == "Waiting Owner" and after.Key == t.expectedKey
        and t.api.is_pin(after.Key) and #t.api.sorted_keys(t.ledger) == 0
end
