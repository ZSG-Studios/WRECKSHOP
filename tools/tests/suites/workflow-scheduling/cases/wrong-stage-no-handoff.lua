function run(t)
    local historical = t.api.view(t.newStage .. "\n" .. t.queue, 7)
    return historical.Valid and historical.CurrentStage == 8
        and t.reason("incomplete-view", t.sample(), historical, t.ledger)
end
