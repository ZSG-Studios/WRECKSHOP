function run(t)
    local event = t.sample()
    event.Waiter.Inputs = t.waiterPin .. "\n"
    event.Authority.WaiterInputs = event.Waiter.Inputs
    return t.reason("scope", event, t.view, t.acknowledged)
end
