function run(t)
    local sample = t.sample()
    sample.Successor.Pickup = ""
    return t.reason("pickup-or-duplicate", sample, t.view, t.acknowledged)
end
