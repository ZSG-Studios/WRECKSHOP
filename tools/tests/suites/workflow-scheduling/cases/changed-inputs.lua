function run(t)
    local sample = t.sample()
    sample.Waiter.Inputs = t.other
    return t.reason("scope", sample, t.view, t.acknowledged)
end
